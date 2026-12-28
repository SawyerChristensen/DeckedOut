import Foundation

// One game after another, each with people picking at random what to do next: open, watch some steps, skip, collapse,
// close, get killed, send, fail to send. `World` does it and judges it.

func arg(_ name: String, _ fallback: Int) -> Int { CommandLine.arguments.firstIndex(of: name).flatMap { CommandLine.arguments.indices.contains($0 + 1) ? Int(CommandLine.arguments[$0 + 1]) : nil } ?? fallback }
let games = arg("--games", 8), seed0 = arg("--seed", 1), people0 = arg("--people", 0), perPerson0 = arg("--devices", 1), cap = arg("--cap", 4000)
let options = Set(CommandLine.arguments.filter { $0.hasPrefix("+") }.map { String($0.dropFirst()) })
setvbuf(stdout, nil, _IOLBF, 0)

@MainActor func play(people: Int, perPerson: Int, seed: UInt64) async -> (World, Bool)? {
    SimRandom.seed(seed)
    let w = World(people: people, perPerson: perPerson)
    let creator = w.devices[0]
    w.be(creator)
    guard let invite = creator.mgr.createNewGameState(seats: (0..<people).map { w.devices[$0 * perPerson].pid }) else { return nil }
    w.sent(creator, invite, "invite")
    // The lobby, straight through (a separate probe attacks it).
    if people > 2 {
        for p in 1..<people {
            let d = w.devices[p * perPerson]
            await w.open(d, w.msgs.count - 1)
            if d.mgr.needsToJoin { w.be(d); d.mgr.joinGame(shouldBroadcast: true); await settle() }
        }
    }
    var idle = 0
    for _ in 0..<cap {
        if !w.failures.isEmpty { return (w, false) }
        let newest = w.msgs.count - 1
        if w.msgs[newest].env.table.isOver { break }
        // Someone who can move, more often than not, so that games get somewhere.
        let env = w.msgs[newest].env
        var d = SimRandom.pick(w.devices)!
        if SimRandom.chance(1, in: 2) {
            let actorPerson: Int
            if env.isHeadToHead { actorPerson = env.senderSeat == env.table.actor ? w.msgs[newest].person : 1 - w.msgs[newest].person }
            else if let a = env.table.actor, let dev = w.devices.first(where: { $0.pid == env.seats[a] }) { actorPerson = dev.person }
            else { actorPerson = w.devices.first { x in !env.seats.contains(x.pid) && x.id % perPerson == 0 }?.person ?? 0 }
            let own = w.devices.filter { $0.person == actorPerson }
            // A move that never left holds the game up: only its own device can send it.
            d = own.first { $0.lost != nil } ?? SimRandom.pick(own)!
        }
        w.be(d)
        let siblingLost = w.devices.contains { $0.person == d.person && $0.id != d.id && $0.lost != nil }
        switch SimRandom.below(20) {
        case 0...4:
            if !d.onScreen {
                if d.active, SimRandom.chance(1, in: 2) { await w.expand(d) }
                else if options.contains("old"), newest >= 1, let had = d.selected, d.known >= env.turnNumber, SimRandom.chance(1, in: 4) {
                    w.count("handed an older message"); await w.open(d, had) // the message this device tapped before
                    d.selected = had
                } else { await w.open(d, newest) }
            } else if d.lost != nil { await w.resend(d) }
        case 5...6: await w.deliver(d)
        case 7...8: if d.onScreen, let n = Optional(d.mgr.pendingSteps.count), n > 0 { let k = 1 + SimRandom.below(n); for _ in 0..<k { w.commit(d) }; w.note("\(w.name(d)) watches \(k), \(d.mgr.pendingSteps.count) left"); w.check(d, "watching") }
        case 9: w.skip(d)
        case 10: w.collapse(d)
        case 11: w.close(d)
        case 12: if !d.active { w.kill(d, saved: true) } else if SimRandom.chance(1, in: 2) { w.close(d); w.kill(d, saved: true) }
        case 13: if options.contains("crash"), SimRandom.chance(1, in: 4) { w.kill(d, saved: false) } else if options.contains("wipe"), SimRandom.chance(1, in: 12), d.lost == nil { w.wipe(d) }
        default:
            if siblingLost { continue }
            guard d.onScreen else { continue }
            // Who took the last seat without a message and then lost the record of it finds the Join button back.
            if d.wasWiped, d.mgr.needsToJoin { w.note("\(w.name(d)) takes the seat again"); d.mgr.joinGame(shouldBroadcast: true); await settle(); idle = 0; continue }
            // A device that is behind and doesn't know may not move: Messages would have delivered it by then.
            if d.mgr.moment == .deciding, d.mgr.turnNumber < env.turnNumber, d.delivered < w.msgs.count { await w.deliver(d); continue }
            if d.mgr.moment == .deciding, d.mgr.lobbyIsFull {
                if options.contains("lose"), SimRandom.chance(1, in: 12) { w.loseNext = true }
                await w.act(d)
                if w.loseNext { w.loseNext = false }
                else if d.lost != nil, SimRandom.chance(1, in: 2) { d.mgr.simSendFailed(d.lost!.data) }
                idle = 0
            } else if !d.mgr.pendingSteps.isEmpty { w.commit(d) }
        }
        idle += 1
        if idle > 600 { w.fail("NOBODY MOVED for 600 rounds after #\(newest)"); }
    }
    if !w.failures.isEmpty { return (w, false) }
    return (w, w.msgs.last!.env.table.isOver)
}

let counts = people0 > 0 ? [people0] : [2, 3, 4, 5]
var bad = false
for people in counts {
    var kinds: [String: (Int, String)] = [:]
    var stats: [String: Int] = [:], messages = 0, finished = 0, played = 0
    for g in 0..<games {
        let seed = UInt64(seed0) &* 1_000_003 &+ UInt64(people * 7919 + g)
        if verbose { print("game \(g) of \(people)") }
        guard let (w, over) = await play(people: people, perPerson: perPerson0, seed: seed) else { break }
        played += 1; messages += w.msgs.count; if over { finished += 1 }
        for (k, v) in w.stats { stats[k, default: 0] += v }
        if let f = w.failures.first {
            let kind = f.split(separator: " ").prefix(3).filter { !$0.hasPrefix("P") }.joined(separator: " ")
            if let k = kinds[kind] { kinds[kind] = (k.0 + 1, k.1) } else { kinds[kind] = (1, "game \(g): " + f + "\n        " + w.log.suffix(16).joined(separator: "\n        ")) }
            bad = true
            if verbose { break }
        }
    }
    print("\(harnessGameType) \(people) people x \(perPerson0) device(s): \(played) games, \(finished) finished, \(messages) messages; \(stats.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: ", "))")
    for (k, v) in kinds.sorted(by: { $0.value.0 > $1.value.0 }) { print("   \(v.0)x \(k)\n      \(v.1)") }
}
print(bad ? "FAILED" : "ok")
exit(bad ? 1 : 0)
