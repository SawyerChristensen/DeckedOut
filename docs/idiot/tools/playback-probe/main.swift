import Foundation

// The player's own turn, played back. One person at a table of three (seat 0 or 2 of a group chat, never head to
// head, so who they are doesn't hang on who sent the message). See run.sh.
// The words are the catalog's keys, since no catalog is loaded here: English, and "1 cards" where the app says "1 card".

typealias Envelope = SeatedEnvelope<IdiotTable>

let game = IdiotManager.shared
let me = UUID()
let others = [UUID(), UUID(), UUID(), UUID()]
var failures = 0
var checks = 0

@MainActor func check(_ condition: Bool, _ what: String) {
    checks += 1
    if !condition {
        failures += 1
        print("    FAILED: \(what)")
    }
}

func settle() async {
    for _ in 0..<4 { await Task.yield() }
}

func describe(_ event: IdiotEvent) -> String {
    func cards(_ list: [Card]) -> String { list.map(IdiotManager.cardName).joined(separator: " + ") }
    switch event {
    case .swapped(let seat, let hand, let up):         return "swapped(seat \(seat): \(cards([hand])) to the table, \(cards([up])) to the hand)"
    case .ready(let seat):                             return "ready(seat \(seat))"
    case .playBegan(let seat):                         return "playBegan(seat \(seat) leads)"
    case .played(let seat, let played, let zone):      return "played(seat \(seat): \(cards(played)) from \(zone.rawValue))"
    case .blindFlipped(let seat, _, let card, let ok): return "blindFlipped(seat \(seat): \(cards([card])), \(ok ? "legal" : "not legal"))"
    case .turnedUp(let seat, _, let card):             return "turnedUp(seat \(seat): \(cards([card])))"
    case .drew(let seat, let count):                   return "drew(seat \(seat): \(count))"
    case .reset(let seat):                             return "reset(seat \(seat))"
    case .burned(let seat, let reason):                return "burned(seat \(seat): \(reason.rawValue))"
    case .pickedUp(let seat, let count):               return "pickedUp(seat \(seat): \(count))"
    case .finished(let seat, let place):               return "finished(seat \(seat): place \(place))"
    case .gameOver(let idiot):                         return "gameOver(idiot: seat \(idiot))"
    }
}

// MARK: What VoiceOver was handed

var heard = IdiotManager.simSpokenCount

/// Everything handed to VoiceOver since this was last asked.
@MainActor func newlySaid() -> [String] {
    let count = IdiotManager.simSpokenCount - heard
    heard = IdiotManager.simSpokenCount
    return Array(IdiotManager.simSpoken.suffix(count))
}

func quoted(_ said: [String]) -> String {
    said.isEmpty ? "(nothing)" : said.map { "\"\($0)\"" }.joined(separator: ", ")
}

// MARK: Finding a turn to play

/// How every seat plays while a position is looked for: the lowest card the pile takes, the 2s and 10s last.
func policy(_ table: IdiotTable, _ seat: Int) -> IdiotDecision {
    if table.phase == .swapping { return .ready }
    if table.zoneInPlay(forSeat: seat) == .faceDown, let index = table.faceDown[seat].firstIndex(where: { $0 != nil }) {
        return .playBlind(index: index)
    }
    let legal = table.legalCards(forSeat: seat)
    let plain = legal.filter { !IdiotTable.isSpecial($0.rank) }
    guard let card = (plain.isEmpty ? legal : plain).min(by: { idiotStrength($0.rank) < idiotStrength($1.rank) }) else { return .pickUp }
    return .play([card])
}

/// A turn of `mySeat`'s: the table it starts on, the turn number of the message that hands it over and who sent
/// that, and what the policy would do with it.
struct Found {
    let start: IdiotTable
    let turn: Int
    let sender: Int
    let decisions: [IdiotDecision]
    let steps: [IdiotStep]
    let after: IdiotTable
}

func findTurn(seats: Int = 3, variant: IdiotVariant = .idiot, mySeat: Int, where wanted: (Found) -> Bool) -> Found {
    for seed in UInt64(1)...1500 {
        var table = IdiotTable.newGame(playerCount: seats, seed: seed, variant: variant)
        var turn = 0
        var previous = (mySeat + seats - 1) % seats
        while let actor = table.actor, turn < 700 {
            let start = table
            var decisions: [IdiotDecision] = []
            var steps: [IdiotStep] = []
            while table.actor == actor {
                let decision = policy(table, actor)
                guard let made = try? table.apply(decision, by: actor) else { fatalError("the policy made a move the engine refuses") }
                decisions.append(decision)
                steps += made
            }
            let found = Found(start: start, turn: turn, sender: previous, decisions: decisions, steps: steps, after: table)
            if actor == mySeat, previous != mySeat, wanted(found) { return found }
            previous = actor
            turn += 1
        }
    }
    fatalError("no such turn in 1500 deals")
}

// MARK: The device

@MainActor func seatIDs(_ count: Int, mySeat: Int) -> [UUID] {
    var rest = others
    return (0..<count).map { $0 == mySeat ? me : rest.removeFirst() }
}

func message(_ session: UUID, seats: [UUID], turn: Int, table: IdiotTable, start: IdiotTable? = nil,
             turns: [SeatedTurn<IdiotDecision>] = [], sender: Int) -> Data {
    let envelope = Envelope(sessionID: session, turnNumber: turn, seats: seats, seatCardBacks: nil, table: table,
                            turnStartTable: start, turns: turns, senderSeat: sender, chatSize: seats.count)
    precondition(envelope.isWellFormed, "the probe built a message the game wouldn't read")
    return try! JSONEncoder().encode(envelope)
}

/// A bubble tapped open.
@MainActor func open(_ data: Data, fromMe: Bool) async {
    game.loadState(from: data, isPlayersTurn: !fromMe, localParticipantID: me, conversationID: "", isExplicitChange: true)
    await settle()
}

/// The process is gone, and with `lostRecords` so is everything the device had saved: another device of theirs.
@MainActor func close(lostRecords: Bool = false) {
    if lostRecords { UserDefaults.standard.removePersistentDomain(forName: "") }
    game.simProcessWasKilled(on: 0)
}

/// The view's part for one step: it has been shown. Prints what was said about it.
@MainActor func showNext(_ label: String, mySeat: Int, live: Bool) {
    guard let step = game.pendingSteps.first?.step else { return }
    _ = game.simCommitNextStep()
    let said = newlySaid()
    print("    \(label) \(describe(step.event))  said: \(quoted(said))")
    let mine = game.seatName(mySeat) + ":"
    switch step.event {
    case .played(let seat, _, _) where seat == mySeat:
        if live {
            check(!said.contains { $0.hasPrefix(mine) }, "a card the player's own tap has just played isn't told back to them")
        } else {
            check(said.first?.hasPrefix(mine) == true, "a card of the player's own that is played back is told as theirs")
        }
    case .ready(let seat) where seat == mySeat:
        check(said.first?.hasPrefix(mine) == true, "the player's own Ready that is played back is told as theirs")
    case .pickedUp(let seat, _) where seat == mySeat:
        check(said.first?.hasPrefix(IdiotManager.youPickedUpText) == true, "the player's own pick-up is told in the second person")
    case .pickedUp, .played, .ready:
        check(said.first?.hasPrefix(mine) == false, "another seat's move isn't told as the player's")
    default:
        break
    }
}

/// One decision, made with the functions the views call.
@MainActor func tapOut(_ decision: IdiotDecision) {
    switch decision {
    case .swap(let hand, let up):
        game.tap(hand, zone: .hand)
        game.tap(up, zone: .faceUp)
    case .ready:
        game.ready()
    case .play(let cards):
        guard let zone = game.viewerZone else { return }
        cards.forEach { game.tap($0, zone: zone) }
        game.confirmSelection()
    case .playBlind(let index):
        game.playBlind(index: index)
    case .pickUp:
        if !game.mustPickUp { game.pickUp() } //by choice: the first tap only arms the button
        game.pickUp()
    }
}

enum Reopen: String {
    case sameMessage = "opens the same message"
    case laterMessage = "opens the next seat's reply"
    case otherDevice = "opens the same message on another device of theirs"
}

/// Plays `found` as `mySeat` (with `taps`, or the policy's decisions one after another), watches `watched` of the
/// steps still waiting once the turn is sent, closes, and opens again. With `pause`, the player also closes in the
/// middle of the turn, after that decision and with that many of its steps shown, and comes back to the bubble.
/// Answers how many steps were waiting when the turn was sent (nil if it couldn't be played that way).
@MainActor func run(_ found: Found, seats: Int = 3, mySeat: Int, taps: [IdiotDecision]? = nil, pause: (after: Int, shown: Int)? = nil,
                    watched: Int, reopen: Reopen) async -> Int? {
    close(lostRecords: true)
    SoundManager.instance.gameEnds = []
    WinTracker.shared.recorded = [:]
    let session = UUID()
    let ids = seatIDs(seats, mySeat: mySeat)
    var sent: [Data] = []
    game.onTurnCompleted = { data, _ in sent.append(data) }

    let bubble = message(session, seats: ids, turn: found.turn, table: found.start, sender: found.sender)
    await open(bubble, fromMe: false)
    while game.simCommitNextStep() {}
    game.simQueueDidEmpty()
    _ = newlySaid()

    // The turn, tap by tap. A decision that keeps the turn has to finish landing before the next can be made.
    let decisions = taps ?? found.decisions
    for (index, decision) in decisions.enumerated() {
        tapOut(decision)
        await settle()
        let said = newlySaid()
        if !said.isEmpty { print("    the taps themselves said: \(quoted(said))") }
        guard index < decisions.count - 1 else { break }
        if let pause, pause.after == index, pause.shown <= game.pendingSteps.count {
            // The turn isn't over and nothing was sent: what was decided so far is in the stash, and comes back with the bubble.
            for _ in 0..<pause.shown { showNext("live:    ", mySeat: mySeat, live: true) }
            let unseen = game.pendingSteps.map(\.step.event)
            let made = game.simMidTurnDecisionCount
            print("    closes in the middle of the turn with \(unseen.count) step(s) waiting, and opens the bubble again")
            game.saveMidTurnState(conversationID: "")
            close()
            await open(bubble, fromMe: false)
            check(game.simMidTurnDecisionCount == made, "the decisions made so far are still made (\(made))")
            check(game.pendingSteps.map(\.step.event) == unseen, "and exactly the steps not yet shown are waiting: \(unseen.map(describe).joined(separator: ", "))")
            _ = newlySaid()
            while !game.pendingSteps.isEmpty { showNext("resumed: ", mySeat: mySeat, live: false) }
            let said = newlySaid()
            if !said.isEmpty { print("    then said: \(quoted(said))") }
        }
        while !game.pendingSteps.isEmpty { showNext("live:    ", mySeat: mySeat, live: true) }
    }
    guard let data = sent.last, sent.count == 1, let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
          let turn = envelope.replayedTurns().last, turn.seat == mySeat else {
        check(false, "the turn was sent, once (\(sent.count) message(s))")
        return nil
    }
    let waiting = game.pendingSteps.count
    guard watched <= waiting else { return nil }
    print("    sent turn \(envelope.turnNumber): \(turn.decisions.count) decision(s), \(turn.steps.count) step(s), \(waiting) still waiting to be shown")
    for _ in 0..<watched { showNext("live:    ", mySeat: mySeat, live: true) }
    let resultsBefore = SoundManager.instance.gameEnds.count
    let unseen = turn.steps.suffix(waiting - watched).map(\.event)
    print("    closes with \(waiting - watched) still waiting; \(reopen.rawValue)")

    close(lostRecords: reopen == .otherDevice)
    var expected = unseen
    switch reopen {
    case .sameMessage:
        await open(data, fromMe: true)
    case .otherDevice:
        expected = turn.steps.map(\.event) //it never saw any of the turn
        await open(data, fromMe: true)
    case .laterMessage:
        var after = envelope.table
        guard let next = after.actor else { return nil }
        var theirs: [IdiotDecision] = []
        while after.actor == next {
            let decision = policy(after, next)
            _ = try! after.apply(decision, by: next)
            theirs.append(decision)
        }
        let reply = message(session, seats: ids, turn: envelope.turnNumber + 1, table: after, start: envelope.turnStartTable,
                            turns: envelope.turns + [SeatedTurn(seat: next, decisions: theirs)], sender: next)
        await open(reply, fromMe: false)
    }

    let queue = game.pendingSteps.map(\.step.event)
    print("    queued: simQueuedTurns=\(game.simQueuedTurns) simQueuedStepCounts=\(game.simQueuedStepCounts)")
    if expected.isEmpty {
        check(!game.simQueuedTurns.contains(envelope.turnNumber), "a turn that was shown to the end isn't queued again")
    } else {
        check(game.simQueuedTurns.first == envelope.turnNumber && game.simQueuedStepCounts.first == expected.count,
              "the player's own turn is queued from its first step not yet shown (\(expected.count) step(s))")
        check(Array(queue.prefix(expected.count)) == expected, "and those are the steps: \(expected.map(describe).joined(separator: ", "))")
    }
    if reopen != .laterMessage { check(queue.count == expected.count, "nothing else is queued") }
    _ = newlySaid()
    var index = 0
    while !game.pendingSteps.isEmpty {
        showNext(index < expected.count ? "playback:" : "reply:   ", mySeat: mySeat, live: false)
        index += 1
    }
    game.simQueueDidEmpty()
    let turnSaid = newlySaid()
    if !turnSaid.isEmpty { print("    then said: \(quoted(turnSaid))") }

    let results = SoundManager.instance.gameEnds
    let wins = WinTracker.shared.recorded[Harness.identity]?.count ?? 0
    print("    phase now: \(game.phase); result sounds before closing: \(resultsBefore), after reopening: \(results.count - resultsBefore); wins recorded: \(wins)")
    let wentOut = turn.steps.contains { if case .finished(let seat, _) = $0.event { return seat == mySeat } else { return false } }
    let ended = envelope.table.isOver
    if ended {
        // The result is given once for each time the finished game is put on screen, and the win is counted once a device.
        check(resultsBefore == (watched == waiting ? 1 : 0), "before closing the result is given only if the last step was shown")
        check(results.count - resultsBefore == 1, "and once when the finished game is opened again")
        check(wins == (reopen == .otherDevice && watched == waiting ? 2 : 1), "the win is recorded once on each device that shows it")
    } else if wentOut, reopen != .otherDevice {
        check(results.count == 1, "going out is cheered once, whichever side of the close its step was shown on")
        check(wins == 0, "and no win is recorded before the game is over")
    } else if !wentOut {
        check(results.isEmpty && wins == 0, "no result is given for a turn that ends nothing")
    }
    return waiting
}

/// Every way of closing on the turn's last decision: none, some, all but one and all of its waiting steps shown.
@MainActor func runAll(_ title: String, _ found: Found, seats: Int = 3, mySeat: Int, taps: [IdiotDecision]? = nil, reopens: [Reopen] = [.sameMessage, .laterMessage]) async {
    print("\n== \(title)")
    print("   the turn as the engine plays it: \(found.steps.map { describe($0.event) }.joined(separator: ", "))")
    var waiting = 0
    var watched = 0
    repeat {
        for reopen in reopens {
            print("  -- \(watched) shown before closing; \(reopen.rawValue)")
            if let count = await run(found, seats: seats, mySeat: mySeat, taps: taps, watched: watched, reopen: reopen) { waiting = count }
        }
        watched += 1
    } while watched <= waiting
}

/// Whether the next seat's answer to `table` would end the game.
func replyEndsGame(_ table: IdiotTable) -> Bool {
    var after = table
    guard let next = after.actor else { return true }
    while after.actor == next { _ = try! after.apply(policy(after, next), by: next) }
    return after.isOver
}

// MARK: The turns

let seat = 1

// One decision, two steps: a card from the hand and the draw that follows it.
do {
    let found = findTurn(mySeat: seat) { turn in
        guard turn.decisions.count == 1, turn.steps.count == 2, turn.turn > 4 else { return false }
        if case .played(_, _, .hand) = turn.steps[0].event, case .drew = turn.steps[1].event { return true }
        return false
    }
    await runAll("one decision: a card from the hand, then the draw", found, mySeat: seat, reopens: [.sameMessage, .laterMessage, .otherDevice])
}

// One decision with as many steps as a turn-ending decision has in Idiot: a 2, the draw, the reset.
do {
    let found = findTurn(mySeat: seat) { turn in
        turn.decisions.count == 1 && turn.steps.count >= 3 && !turn.after.isOver
            && !turn.steps.contains { if case .finished = $0.event { return true } else { return false } }
    }
    await runAll("one decision, three steps", found, mySeat: seat)
}

// A blind card the pile refuses: the pile comes to the hand with it.
do {
    let found = findTurn(mySeat: seat) { turn in
        guard turn.decisions.count == 1, turn.steps.count == 2 else { return false }
        if case .blindFlipped(_, _, _, false) = turn.steps[0].event, case .pickedUp = turn.steps[1].event { return true }
        return false
    }
    await runAll("a face-down card the pile refuses, and the pick-up that follows", found, mySeat: seat)
}

// Vändtia: the pile taken by choice (two taps), and a face-up card that turns up the one under it.
do {
    let found = findTurn(variant: .vandtia, mySeat: seat) { turn in
        turn.turn > 4 && turn.start.canPickUp(forSeat: seat) && !turn.start.mustPickUp(forSeat: seat) && turn.start.pile.count >= 3
    }
    var after = found.start
    let steps = try! after.apply(.pickUp, by: seat)
    await runAll("Vändtia: the pile taken by choice",
                 Found(start: found.start, turn: found.turn, sender: found.sender, decisions: [.pickUp], steps: steps, after: after),
                 mySeat: seat, taps: [.pickUp])
}
do {
    let found = findTurn(variant: .vandtia, mySeat: seat) { turn in
        turn.decisions.count == 1 && !turn.after.isOver && turn.steps.contains { if case .turnedUp = $0.event { return true } else { return false } }
    }
    await runAll("Vändtia: a face-up card played, the card under it turned up", found, mySeat: seat)
}

// Going out while the other two play on, and the play that ends the game.
do {
    let found = findTurn(mySeat: seat) { turn in
        guard !turn.after.isOver, !replyEndsGame(turn.after), case .finished(seat, _)? = turn.steps.last?.event else { return false }
        return true
    }
    await runAll("going out while the others play on", found, mySeat: seat)
}
do {
    let found = findTurn(mySeat: seat) { turn in
        guard turn.decisions.count == 1, case .gameOver(let idiot)? = turn.steps.last?.event else { return false }
        return idiot != seat
    }
    await runAll("the play that ends the game", found, mySeat: seat, reopens: [.sameMessage, .otherDevice])
}

// The longest turn the game has: the last seat to say Ready is also the one to lead. Three swaps, Ready, a 10 that
// burns the pile, and the card played after it.
do {
    let last = 2
    var longest: (start: IdiotTable, taps: [IdiotDecision], steps: [IdiotStep], after: IdiotTable)? = nil
    for seed in UInt64(1)...4000 where longest == nil {
        var table = IdiotTable.newGame(playerCount: 3, seed: seed)
        _ = try! table.apply(.ready, by: 0)
        _ = try! table.apply(.ready, by: 1)
        let start = table
        var taps: [IdiotDecision] = zip(start.hands[last], start.faceUp[last]).map { .swap(hand: $0, up: $1) }
        var steps: [IdiotStep] = []
        var legal = true
        for swap in taps { if let made = try? table.apply(swap, by: last) { steps += made } else { legal = false } }
        guard legal, let made = try? table.apply(.ready, by: last), table.actor == last else { continue }
        steps += made
        taps.append(.ready)
        guard let ten = table.hands[last].first(where: { $0.rank == .ten }), let burn = try? table.apply(.play([ten]), by: last),
              table.actor == last else { continue }
        steps += burn
        taps.append(.play([ten]))
        guard case .play(let cards) = policy(table, last), !IdiotTable.isSpecial(cards[0].rank),
              let played = try? table.apply(.play(cards), by: last), table.actor != last, played.count >= 2 else { continue }
        steps += played
        taps.append(.play(cards))
        longest = (start, taps, steps, table)
    }
    guard let longest else { fatalError("no deal where the last seat to say Ready leads with a 10") }
    let found = Found(start: longest.start, turn: 2, sender: 1, decisions: longest.taps, steps: longest.steps, after: longest.after)
    await runAll("the longest turn: three swaps, Ready, a 10 that burns the pile, another card (\(longest.steps.count) steps)", found,
                 mySeat: last, taps: longest.taps, reopens: [.sameMessage, .laterMessage, .otherDevice])

    // The same turn, left in the middle: after the 10, with none, one, two or all three of its steps shown.
    print("\n== the longest turn, closed in the middle and again at its end")
    for shown in 0...3 {
        print("  -- closes after the 10 with \(shown) of its steps shown; then plays on, closes with 1 of 2 shown, opens the same message")
        _ = await run(found, mySeat: last, taps: longest.taps, pause: (after: 4, shown: shown), watched: 1, reopen: .sameMessage)
    }
}

print(failures == 0 ? "\nplayback probe PASSED (\(checks) checks)" : "\nplayback probe FAILED: \(failures) of \(checks) checks")
exit(failures == 0 ? 0 : 1)
