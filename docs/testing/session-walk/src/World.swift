import Foundation

// Many devices, each with its own manager (its process) and its own settings store (its disk), playing one game while
// they open, half-watch, collapse, expand, close, get killed, and get messages in place, late, or handed back.
// An account of every step each device has shown, kept here and not by the game, says what may be queued: nothing
// that was shown, and everything the message carries that wasn't.

typealias Env = SeatedEnvelope<GameTable>
struct Key: Hashable { let turn: Int; let step: Int }
struct Msg { let index: Int; let person: Int; let device: Int; let kind: String; let data: Data; let env: Env }
struct Turn { let number: Int; let seat: Int; let device: Int; let person: Int; let start: GameTable; let steps: [GameTable.Step] }

func settle() async { for _ in 0..<5 { await Task.yield() } }
func readable(_ input: Data?) -> String {
    guard let input else { return "nothing" }
    guard let json = try? JSONSerialization.jsonObject(with: input, options: [.fragmentsAllowed]),
          let sorted = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .fragmentsAllowed]) else { return input.base64EncodedString() }
    return String(decoding: sorted, as: UTF8.self)
}

@MainActor final class Device {
    let id: Int, person: Int, pid: UUID
    var mgr = GameManager()
    var active = false, onScreen = false
    var selected: Int? = nil
    var delivered = 0
    var shown: [Key: Int] = [:]           // steps of sent turns this device has shown -> the turn it was on then
    var localTurn = -1
    var localSteps: [GameTable.Step] = []
    var known = -1
    var closed: (turn: Int, decisions: Int, input: String)? = nil
    var lost: (data: Data, turn: Int)? = nil
    var killedSinceLost = false
    var localStart: GameTable? = nil
    var wasWiped = false
    var shownLocal: Set<Int> = []         // steps shown of the turn this device is still taking
    func hasShown(_ key: Key) -> Bool { localTurnIsOpen && key.turn == localTurn ? shownLocal.contains(key.step) : shown[key] != nil }
    init(_ id: Int, person: Int) {
        self.id = id; self.person = person
        pid = UUID(uuidString: String(format: "5EA7%04X-0000-4000-8000-000000000000", id + 1))!
    }
}

@MainActor final class World {
    let people: Int, perPerson: Int
    var devices: [Device] = []
    var msgs: [Msg] = []
    var truth: [Int: Turn] = [:]
    var log: [String] = []
    var failures: [String] = []
    var stats: [String: Int] = [:]
    var loseNext = false
    init(people: Int, perPerson: Int) {
        self.people = people; self.perPerson = perPerson
        for p in 0..<people { for _ in 0..<perPerson { devices.append(Device(devices.count, person: p)) } }
        for d in devices { UserDefaults.stores[d.id] = UserDefaults(); wire(d) }
    }
    func note(_ s: String) { log.append(s); if verbose { print("   " + s) } }
    func fail(_ s: String) { failures.append(s); note("FAIL " + s) }
    func count(_ s: String) { stats[s, default: 0] += 1 }
    func name(_ d: Device) -> String { perPerson > 1 ? "P\(d.person)\(["a", "b", "c"][d.id % perPerson])" : "P\(d.person)" }

    func wire(_ d: Device) {
        d.mgr.onTurnCompleted = { [weak self, weak d] data, _ in guard let self, let d else { return }; self.sent(d, data, "move") }
        d.mgr.onJoinCompleted = { [weak self, weak d] data, _ in guard let self, let d else { return }; self.sent(d, data, "join") }
    }
    func be(_ d: Device) { Harness.identity = d.id; CurrentTheme.shared.selectedName = "simBack\(d.id)" }

    func sent(_ d: Device, _ data: Data, _ kind: String) {
        guard let env = try? JSONDecoder().decode(Env.self, from: data) else { fail("unreadable \(kind)"); return }
        if kind == "move", env.turns.count > 0 {
            let replay = env.replayedTurns()
            if replay.count != env.turns.count { fail("the payload of turn \(env.turnNumber) doesn't replay") }
            if let last = replay.last {
                if truth[env.turnNumber] == nil || truth[env.turnNumber]!.device != d.id {
                    if let old = truth[env.turnNumber], old.steps != last.steps || old.start != last.start { fail("FORK two different turns \(env.turnNumber): by \(name(devices[old.device])) and \(name(d))") }
                    for other in devices where other.id != d.id && other.localTurn == env.turnNumber { count("turns begun here and taken on the other device") }
                    truth[env.turnNumber] = Turn(number: env.turnNumber, seat: last.seat, device: d.id, person: d.person, start: last.start, steps: last.steps)
                }
            }
            d.known = max(d.known, env.turnNumber)
        }
        if loseNext, kind == "move" {
            loseNext = false
            d.lost = (data, env.turnNumber)
            count("lost sends")
            note("\(name(d))'s move (turn \(env.turnNumber)) never left the device")
            return
        }
        if let last = msgs.last, kind == "move", env.turnNumber <= last.env.turnNumber { fail("FORK turn \(env.turnNumber) sent by \(name(d)) after turn \(last.env.turnNumber)") }
        msgs.append(Msg(index: msgs.count, person: d.person, device: d.id, kind: kind, data: data, env: env))
        note("#\(msgs.count - 1) \(kind) by \(name(d)) turn \(env.turnNumber) (\(env.turns.last.map { "seat \($0.seat)" } ?? "-"), \(truth[env.turnNumber]?.steps.count ?? 0) steps)")
        if kind == "move" { be(d); d.mgr.clearMidTurnState(conversationID: "c"); d.mgr.simSendSucceeded(data) }
    }

    func load(_ d: Device, _ index: Int, explicit: Bool) {
        be(d)
        let m = msgs[index]
        d.mgr.loadState(from: m.data, isPlayersTurn: m.person != d.person, localParticipantID: d.pid, is1v1: people == 2, conversationID: "c", isExplicitChange: explicit)
        if explicit { d.closed = nil }
        d.known = max(d.known, d.mgr.turnNumber)
    }

    // MARK: identification of queued steps

    /// Every step the device's queue may hold, in order: the turns the loaded payload carries, then its own unsent decisions.
    func timeline(_ d: Device) -> [(key: Key, step: GameTable.Step)] {
        var line: [(Key, GameTable.Step)] = []
        for t in max(0, d.mgr.turnNumber - 14)...max(0, d.mgr.turnNumber) { guard let turn = truth[t] else { continue }; for (i, s) in turn.steps.enumerated() { line.append((Key(turn: t, step: i), s)) } }
        if d.localTurn == d.mgr.turnNumber + 1, !d.mgr.turnDecisions.isEmpty || d.localTurnIsOpen { for (i, s) in d.localSteps.enumerated() { line.append((Key(turn: d.localTurn, step: i), s)) } }
        return line
    }
    func keys(_ d: Device) -> [Key]? {
        let pending = d.mgr.pendingSteps.map(\.step)
        guard !pending.isEmpty else { return [] }
        let line = timeline(d)
        guard line.count >= pending.count else { return nil }
        // The queue has to end where the timeline ends.
        let tail = line.suffix(pending.count)
        guard zip(tail, pending).allSatisfy({ $0.0.step == $0.1 }) else { return nil }
        return tail.map(\.key)
    }

    /// What must hold of any device's game at any moment.
    func check(_ d: Device, _ what: String) {
        be(d)
        guard d.mgr.sessionID != nil, d.mgr.lobbyIsFull else { return }
        let m = d.mgr
        guard let queue = keys(d) else {
            fail("QUEUE \(name(d)) after \(what): the \(m.pendingSteps.count) queued step(s) are not the end of the game's steps up to turn \(m.turnNumber) (+\(m.turnDecisions.count) local) | \(m.simSummary)")
            return
        }
        // The table on screen is the one the first queued step starts from.
        if let key = queue.first {
            let local = d.localTurnIsOpen && key.turn == d.localTurn
            let before: GameTable? = local ? (key.step > 0 ? d.localSteps[key.step - 1].after : d.localStart)
                : key.step > 0 ? truth[key.turn]?.steps[key.step - 1].after : truth[key.turn]?.start
            if let before, before != m.displayTable { fail("TABLE \(name(d)) after \(what): what is on screen isn't where the queue starts (turn \(key.turn) step \(key.step)) | \(m.simSummary)") }
        } else if m.displayTable != m.table {
            fail("TABLE \(name(d)) after \(what): nothing queued, but the table on screen isn't the game's | \(m.simSummary)")
        }
        if let last = m.pendingSteps.last, last.step.after != m.table { fail("TABLE \(name(d)) after \(what): the queue doesn't end on the table") }
        let expected = m.turnDecisions.isEmpty ? (truth[m.turnNumber]?.steps.last?.after ?? msgs.last(where: { $0.env.turnNumber == m.turnNumber })?.env.table) : d.localSteps.last?.after
        if let expected, expected != m.table { fail("TABLE \(name(d)) after \(what): the game isn't at turn \(m.turnNumber)'s table | \(m.simSummary)") }
    }

    /// After an explicit load: is anything queued that was seen, or missing that wasn't?
    func checkQueue(_ d: Device, _ what: String) {
        guard d.mgr.lobbyIsFull, let queue = keys(d) else { return }
        let m = d.mgr
        let set = Set(queue)
        for key in queue where d.hasShown(key) {
            fail("SEEN STEP AGAIN \(name(d)) \(what): turn \(key.turn) step \(key.step) was shown and is queued again | \(m.simSummary)")
            return
        }
        // The turns the message carries
        guard let env = msgs.last(where: { $0.env.turnNumber == m.turnNumber })?.env ?? d.lost.flatMap({ try? JSONDecoder().decode(Env.self, from: $0.data) }) else { return }
        guard !env.turns.isEmpty else { return }
        for t in (m.turnNumber - env.turns.count + 1)...max(m.turnNumber, m.turnNumber - env.turns.count + 1) {
            guard let turn = truth[t] else { continue }
            for i in turn.steps.indices {
                let key = Key(turn: t, step: i)
                if d.shown[key] == nil, !set.contains(key) {
                    fail("NOT SHOWN \(name(d)) \(what): turn \(t) step \(i) of \(turn.steps.count) (by \(name(devices[turn.device]))) was never shown and isn't queued; queued \(queue.first.map { "from turn \($0.turn) step \($0.step)" } ?? "nothing") | \(m.simSummary)")
                    return
                }
            }
        }
    }

    // MARK: what happens to a device

    func open(_ d: Device, _ index: Int) async {
        let wasActive = d.active
        let expected = d.closed
        d.active = true
        d.selected = index
        if !wasActive { d.delivered = msgs.count }
        load(d, index, explicit: false)
        load(d, index, explicit: true)
        d.onScreen = true
        await settle()
        note("\(name(d)) opens #\(index) (turn \(msgs[index].env.turnNumber)) -> turn \(d.mgr.turnNumber), queue \(queueText(d))")
        verifyOpen(d, expected, "opening #\(index)")
    }
    func queueText(_ d: Device) -> String {
        guard let q = keys(d) else { return "?" }
        if q.isEmpty { return "empty" }
        return "\(q.count): \(q.first!.turn).\(q.first!.step)…\(q.last!.turn).\(q.last!.step)"
    }
    func verifyOpen(_ d: Device, _ expected: (turn: Int, decisions: Int, input: String)?, _ what: String) {
        check(d, what)
        guard failures.isEmpty else { return }
        checkQueue(d, what)
        if d.mgr.lobbyIsFull, d.mgr.turnNumber < d.known { fail("REWOUND \(name(d)) \(what): went back to turn \(d.mgr.turnNumber), having had turn \(d.known) | \(d.mgr.simSummary)") }
        if let expected, expected.turn == d.mgr.turnNumber {
            if d.mgr.simMidTurnDecisionCount != expected.decisions { fail("LOST DECISIONS \(name(d)) \(what): closed with \(expected.decisions), now \(d.mgr.simMidTurnDecisionCount) | \(d.mgr.simSummary)") }
            else if readable(d.mgr.simPendingInput) != expected.input { fail("LOST INPUT \(name(d)) \(what): closed holding \(expected.input), now \(readable(d.mgr.simPendingInput)) | \(d.mgr.simSummary)") }
        }
        if let lost = d.lost, lost.turn == d.mgr.turnNumber, !d.mgr.hasUndeliveredMove, d.killedSinceLost { fail("LOST MOVE \(name(d)) \(what): isn't offered again") }
    }
    func deliver(_ d: Device) async {
        guard d.active, d.delivered < msgs.count else { return }
        let index = d.delivered
        d.delivered += 1
        guard msgs[index].device != d.id else { return }
        let before = d.mgr.turnNumber
        let queued = d.mgr.pendingSteps.count
        load(d, index, explicit: false)
        await settle()
        note("\(name(d)) gets #\(index) (turn \(msgs[index].env.turnNumber)) in place\(d.onScreen ? "" : ", collapsed"), turn \(before) -> \(d.mgr.turnNumber), queue \(queued) -> \(queueText(d))")
        check(d, "getting #\(index) in place")
        if failures.isEmpty, d.onScreen { checkQueue(d, "getting #\(index) in place") }
    }
    func markShown(_ d: Device, _ key: Key, _ what: String) {
        if d.localTurnIsOpen, key.turn == d.localTurn { d.shownLocal.insert(key.step) } else { d.shown[key] = d.mgr.turnNumber }
    }
    func commit(_ d: Device) {
        be(d)
        guard d.onScreen, let key = keys(d)?.first else { return }
        _ = d.mgr.simCommitNextStep()
        markShown(d, key, "commit")
        if d.mgr.pendingSteps.isEmpty { d.mgr.simQueueDidEmpty() }
    }
    func skip(_ d: Device) {
        be(d)
        guard d.onScreen, let queue = keys(d), !queue.isEmpty else { return }
        d.mgr.simSkipAnimations()
        for key in queue { markShown(d, key, "skip") }
        d.mgr.simQueueDidEmpty()
        note("\(name(d)) skips \(queue.count)")
        check(d, "a skip")
    }
    func save(_ d: Device) {
        be(d)
        guard d.mgr.sessionID != nil else { return }
        d.mgr.saveMidTurnState(conversationID: "c")
        if d.mgr.lobbyIsFull { d.closed = (d.mgr.turnNumber, d.mgr.simMidTurnDecisionCount, readable(d.mgr.simPendingInput)) }
    }
    func collapse(_ d: Device) { guard d.onScreen else { return }; save(d); d.onScreen = false; note("\(name(d)) collapses with \(d.mgr.pendingSteps.count) queued") }
    func expand(_ d: Device) async {
        guard d.active, !d.onScreen, let index = d.selected else { return }
        let expected = d.closed
        load(d, index, explicit: true)
        d.onScreen = true
        await settle()
        note("\(name(d)) expands on #\(index) (turn \(msgs[index].env.turnNumber)) -> turn \(d.mgr.turnNumber), queue \(queueText(d))")
        verifyOpen(d, expected, "expanding on #\(index)")
    }
    func close(_ d: Device) { guard d.active else { return }; save(d); d.active = false; d.onScreen = false; note("\(name(d)) closes with \(d.mgr.pendingSteps.count) queued") }
    func kill(_ d: Device, saved: Bool) {
        be(d)
        if !saved { d.closed = nil } //a card picked but not played may be lost; what has been shown is on file as it lands
        d.active = false; d.onScreen = false
        d.mgr.onTurnCompleted = nil; d.mgr.onJoinCompleted = nil
        d.mgr = GameManager()
        wire(d)
        if d.lost != nil { d.killedSinceLost = true }
        note("\(name(d))'s process is \(saved ? "killed" : "KILLED WITHOUT SAVING")")
    }
    func wipe(_ d: Device) {
        kill(d, saved: false)
        UserDefaults.stores[d.id] = UserDefaults()
        d.shown = [:]; d.closed = nil; d.known = -1; d.localTurn = -1; d.localSteps = []; d.shownLocal = []; d.lost = nil
        d.wasWiped = true
        note("\(name(d)) loses its records")
    }
    func act(_ d: Device) async {
        be(d)
        guard d.onScreen, d.mgr.moment == .deciding, !d.mgr.hasUndeliveredMove else { return }
        let base = d.mgr.turnNumber
        let table = d.mgr.turnDecisions.isEmpty ? d.mgr.table : nil
        if let table { d.localTurn = base + 1; d.localSteps = []; d.shownLocal = []; d.localStart = table }
        let action = d.mgr.simAutoplay()
        let sentNow = d.mgr.turnNumber > base
        note("\(name(d)): \(action ?? "nothing")\(sentNow ? " and the turn is sent" : "")")
        if let action, action.hasPrefix("BUG:") { fail(action) }
        if !sentNow { d.localSteps = replay(d.mgr.turnDecisions, from: d.localStart) }
        await settle()
        if sentNow { d.localSteps = truth[base + 1]?.steps ?? [] }
        // What of this turn isn't waiting has been shown (a game may skip its own steps as it takes the tap).
        let waiting = Set(keys(d) ?? [])
        for i in d.localSteps.indices { let key = Key(turn: base + 1, step: i); if !waiting.contains(key), !d.hasShown(key) { if d.localTurnIsOpen { d.shownLocal.insert(i) } else { d.shown[key] = base }; if !d.shownLocal.contains(i) { count("a step the game skipped as it took the tap") } } }
        check(d, "acting")
    }
    func replay(_ decisions: [GameTable.Decision], from start: GameTable?) -> [GameTable.Step] {
        guard var table = start else { return [] }
        var steps: [GameTable.Step] = []
        for decision in decisions { if let seat = table.actor, let more = try? table.apply(decision, by: seat) { steps += more } }
        return steps
    }
    func resend(_ d: Device) async {
        be(d)
        guard d.lost != nil, d.onScreen, d.mgr.hasUndeliveredMove else { return }
        d.lost = nil; d.killedSinceLost = false
        note("\(name(d)) sends its move again")
        d.mgr.resendLastMove()
        await settle()
    }
}
extension Device {
    var localTurnIsOpen: Bool { localTurn == mgr.turnNumber + 1 && !mgr.turnDecisions.isEmpty }
}

nonisolated(unsafe) var verbose = CommandLine.arguments.contains("-v")
