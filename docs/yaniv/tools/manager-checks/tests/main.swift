import Foundation

// Checks of the real YanivManager at the moments neither harness looks at: what a bubble makes of a doctored
// message, what a player who has just lost is told while the last round's results are up, the taps of a player who
// changes their mind, that a round's results have their time on screen once, and only once, on every device that
// sees the round scored, wherever the extension was closed, and what a player's own turn sounds like when it is
// played back.
// usage: run.sh

// Everything here runs on the main actor, as the manager's callers do in the app: a send the manager defers a tick
// goes out when a check yields.
setvbuf(stdout, nil, _IOLBF, 0)

var failures = 0
var checks = 0

@MainActor func check(_ condition: @autoclosure () -> Bool, _ message: @autoclosure () -> String) {
    checks += 1
    guard !condition() else { return }
    failures += 1
    print("FAIL: \(message())")
}

let game = YanivManager.shared
var sent: [Data] = []
game.onTurnCompleted = { data, _ in sent.append(data) }

/// Lets a send that the manager deferred a tick go out.
@MainActor func settle() async {
    for _ in 0..<4 { await Task.yield() }
}

// MARK: - Tables and messages

@MainActor func card(_ id: Int) -> YanivCard { YanivCard(id: id) }

/// A resting 54-card table with these hands (card ids; an empty hand is a seat that is out), one card on the pile
/// and the rest in the stock.
@MainActor func dealt(hands: [[Int]], scores: [Int], current: Int, seed: UInt64 = 7) -> YanivTable {
    var table = YanivTable.newGame(playerCount: hands.count, seed: seed)
    let held = Set(hands.joined())
    let rest = (0..<54).filter { !held.contains($0) }.map(card)
    table.hands = hands.map { $0.map(card) }
    table.activeSeats = hands.map { !$0.isEmpty }
    table.discardPile = [rest[0]]
    table.lastPlayCount = 1
    table.stock = Array(rest.dropFirst())
    table.scores = scores
    table.currentSeat = current
    return table
}

let people = (0..<5).map { _ in UUID() }

/// A message of a new game each time, so nothing one check's device remembers reaches the next.
@MainActor func message(table: YanivTable, start: YanivTable? = nil, turns: [SeatedTurn<YanivDecision>] = [], sender: Int) -> YanivV2GameState {
    let seats = table.playerCount == 2 ? SeatedLobby.headToHeadSeats : Array(people.prefix(table.playerCount))
    return YanivV2GameState(sessionID: UUID(), turnNumber: 9, seats: seats, seatCardBacks: nil, table: table, turnStartTable: start,
                            turns: turns, senderSeat: sender, chatSize: table.playerCount)
}

/// The bubble is tapped open on a device that has only just launched. `seat` is whose device it is.
@MainActor func open(_ state: YanivV2GameState, seat: Int) {
    guard let data = try? JSONEncoder().encode(state) else { check(false, "a message wouldn't encode"); return }
    game.simProcessWasKilled(on: 0)
    // Head to head a device knows its seat from who sent the message; in a group from its own identifier.
    game.loadState(from: data, isPlayersTurn: seat != state.senderSeat, localParticipantID: state.isHeadToHead ? UUID() : people[seat],
                   conversationID: "checks", isExplicitChange: true)
    check(game.mySeat == seat, "opened as seat \(seat), seated as \(String(describing: game.mySeat))")
}

/// What the view's step driver does (`YanivGameView.runSteps`): before each waiting step it puts up the results
/// panel the manager owes, if any, and the manager hears of every panel once it has had its time on screen.
/// Returns how many results panels had their time, and calls `afterEach` once a step has landed.
///
/// `steps` stops it after that many steps, as closing the extension does. `closingUnderPanel`: the last of them
/// scored a round, and its panel was still up when the extension closed, so the manager never heard it was shown.
@MainActor @discardableResult
func showEverything(steps limit: Int? = nil, closingUnderPanel: Bool = false, afterEach: (YanivEvent) -> Void = { _ in }) -> Int {
    var panels = 0
    var landed = 0
    while true {
        let isLast = landed == limit
        if !(isLast && closingUnderPanel), let owed = game.roundResultToShow {
            panels += 1
            game.roundResultWasShown(owed)
            continue
        }
        guard !isLast, let pending = game.pendingSteps.first else { break }
        game.commitStep(id: pending.id)
        landed += 1
        afterEach(pending.step.event)
    }
    if game.pendingSteps.isEmpty { game.simQueueDidEmpty() }
    return panels
}

/// What a turn has picked but not played (`stashExtra`), as text that reads the same whatever order its JSON keys
/// were written in: two encodings of the same input are not the same bytes.
@MainActor func readable(_ input: Data?) -> String {
    guard let input, let object = try? JSONSerialization.jsonObject(with: input),
          let sorted = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "nothing picked" }
    return String(decoding: sorted, as: UTF8.self)
}

@MainActor func kind(_ event: YanivEvent) -> String {
    switch event {
    case .roundBegan: return "roundBegan"
    case .discarded: return "discarded"
    case .drew: return "drew"
    case .stockReshuffled: return "stockReshuffled"
    case .roundScored: return "roundScored"
    case .gameOver: return "gameOver"
    }
}

// MARK: - A seat number from a message can be any Int

/// The bubble names seats from numbers it reads off a payload. Whatever the number, naming a seat never traps,
/// and for the seats that are at the table it says what it always did.
@MainActor func seatNamesAreTotal() {
    let wild = [Int.max, Int.min, Int.max - 1, Int.min + 1, -1, -7, 5, 6, 1_000, -1_000]
    for count in 2...5 {
        let seats = Array(0..<count)
        for seat in wild + seats {
            for viewer in wild + seats {
                let relative = YanivManager.relativeSeat(of: seat, playerCount: count, viewerSeat: viewer)
                check(seats.contains(relative), "relativeSeat(\(seat), of \(count), from \(viewer)) = \(relative)")
            }
            for viewer in [Int?.none] + seats.map(Optional.some) {
                check(!YanivManager.seatName(seat, playerCount: count, viewerSeat: viewer).isEmpty, "seat \(seat) of \(count) has no name from \(String(describing: viewer))")
                check(!YanivManager.callHeadline(callerSeat: seat, playerCount: count, viewerSeat: viewer).isEmpty, "no call headline for seat \(seat)")
            }
        }
        for seat in seats {
            for viewer in seats {
                check(YanivManager.relativeSeat(of: seat, playerCount: count, viewerSeat: viewer) == (seat - viewer + count) % count,
                      "relativeSeat(\(seat), of \(count), from \(viewer)) moved")
            }
            check(YanivManager.seatName(seat, playerCount: count, viewerSeat: nil).hasSuffix("\(seat + 1)"), "a watcher's name for seat \(seat) isn't its number")
        }
    }
    check(YanivManager.relativeSeat(of: 3, playerCount: 0, viewerSeat: 1) == 0, "no seats: relativeSeat")
}

/// A message whose last turn names a seat no table has. The envelope refuses it, so it never reaches a view:
/// opened, it is a message that can't be read. The bubble's own line about who called is nil for it all the same
/// (it was a trap), whatever an envelope lets through.
@MainActor func doctoredTurnSeat() {
    let table = dealt(hands: [[1, 2], [3, 4], [5, 6]], scores: [0, 0, 0], current: 1)
    for seat in [Int.max, Int.min] {
        let doctored = YanivV2GameState(sessionID: UUID(), turnNumber: 9, seats: Array(people.prefix(3)), seatCardBacks: nil, table: table,
                                        turns: [SeatedTurn(seat: seat, decisions: [.callYaniv])], senderSeat: 0, chatSize: 4)
        guard let data = try? JSONEncoder().encode(doctored), let state = try? JSONDecoder().decode(YanivV2GameState.self, from: data) else {
            check(false, "the doctored message didn't survive the wire")
            continue
        }
        check(state.lastActorSeat == seat, "the doctored seat didn't survive the wire")
        for viewer in [Int?.none, 1] {
            // YanivTranscriptV2.callLine, as written.
            let line = state.roundCaller.map { YanivManager.callHeadline(callerSeat: $0, playerCount: state.table.playerCount, viewerSeat: viewer) }
            check(line == nil, "a turn by seat \(seat) put a call line in the bubble: \(line ?? "")")
            // And the rest of what the bubble says under the table.
            check(YanivManager.waitingStatus(for: state.table, seenFrom: viewer) != nil || viewer == state.table.actor, "no waiting line for viewer \(String(describing: viewer))")
        }
        check(!state.isWellFormed, "the envelope takes a message whose turn names seat \(seat)")
        game.simProcessWasKilled(on: 0)
        game.loadState(from: data, isPlayersTurn: true, localParticipantID: people[1], conversationID: "checks", isExplicitChange: true)
        check(game.loadFailed && game.pendingSteps.isEmpty && game.phase != .playPhase, "a message whose turn names seat \(seat) was opened as a game")
    }
}

// MARK: - Who is out, and who has just lost

/// The player beaten by the call that ends a two-person game is over the limit a step before the game is over.
/// They are never told they are out and may keep watching, and their cards stay where they are.
@MainActor func loserOfTheLastRound() {
    let start = dealt(hands: [[9, 10, 11], [52, 0]], scores: [190, 150], current: 1)
    var end = start
    guard (try? end.apply(.callYaniv, by: 1)) != nil, end.isOver, end.winningSeat == 1 else { check(false, "last round: the call didn't end the game"); return }
    open(message(table: end, start: start, turns: [SeatedTurn(seat: 1, decisions: [.callYaniv])], sender: 1), seat: 0)
    check(game.pendingSteps.map { kind($0.step.event) } == ["roundScored", "gameOver"], "last round: steps \(game.pendingSteps.map { kind($0.step.event) })")
    check(!game.isEliminated, "last round: out before the call is shown")
    showEverything { event in
        check(!game.isEliminated, "last round: the loser is told they are out and can keep watching after \(kind(event))")
        check(game.displayedHand.count == 3, "last round: the loser's cards are gone after \(kind(event))")
        check(!game.handAllowsCall, "last round: the loser's hand is lit as callable after \(kind(event))")
    }
    check(game.phase == .gameEndPhase && game.displayOpponentHasWon && !game.isEliminated, "last round: the loser's end of the game")
}

/// A round that puts one of three players out while the other two play on: that player is out from the moment the
/// round is scored, for the rest of the game.
@MainActor func outWhileTheGameGoesOn() {
    let start = dealt(hands: [[9, 10, 11], [0, 1], [22, 23]], scores: [180, 10, 20], current: 1)
    var end = start
    guard (try? end.apply(.callYaniv, by: 1)) != nil, end.actor == 1, let first = end.hands[1].first else { check(false, "out: the call didn't start a round for its caller"); return }
    let discard = YanivDecision.discardAndDraw(discard: [first], source: .stock)
    guard (try? end.apply(discard, by: 1)) != nil, end.actor == 2, !end.activeSeats[0] else { check(false, "out: the turn didn't pass to seat 2"); return }
    open(message(table: end, start: start, turns: [SeatedTurn(seat: 1, decisions: [.callYaniv, discard])], sender: 1), seat: 0)
    check(!game.isEliminated && game.displayedHand.count == 3, "out: out before the call is shown")
    var scored = false
    showEverything { event in
        if case .roundScored = event { scored = true }
        check(game.isEliminated == scored, "out: isEliminated is \(game.isEliminated) after \(kind(event))")
        if case .roundBegan = event { check(game.displayedHand.isEmpty, "out: still holding cards in the next round") }
    }
    check(game.phase == .idlePhase && game.isEliminated && !game.handAllowsCall, "out: the player's state once the turn is shown")
    check(game.waitingStatus != nil, "out: nobody is named as being waited on")
}

/// The last round of a three-seat game, seen by the seat that was already out (still out while its results are
/// up) and by the seat that loses by it (never "out").
@MainActor func lastRoundOfAGroup() {
    let start = dealt(hands: [[], [0, 1], [9, 10, 11]], scores: [215, 50, 190], current: 1)
    var end = start
    guard start.isWellFormed, (try? end.apply(.callYaniv, by: 1)) != nil, end.isOver, end.winningSeat == 1 else { check(false, "group end: the call didn't end the game"); return }
    let turns = [SeatedTurn(seat: 1, decisions: [YanivDecision.callYaniv])]

    open(message(table: end, start: start, turns: turns, sender: 1), seat: 0)
    check(game.isEliminated, "group end: the seat that was out isn't, before the call is shown")
    showEverything { event in
        if case .roundScored = event { check(game.isEliminated, "group end: the seat that was already out isn't while the results are up") }
        if case .gameOver = event { check(!game.isEliminated, "group end: still out of a game that is over") }
    }
    check(game.phase == .gameEndPhase && game.displayOpponentHasWon, "group end: the end for the seat that was out")

    open(message(table: end, start: start, turns: turns, sender: 1), seat: 2)
    check(!game.isEliminated, "group end: seat 2 is out before the call is shown")
    showEverything { event in
        check(!game.isEliminated, "group end: seat 2, who lost by this round, is told they are out after \(kind(event))")
        check(game.displayedHand.count == 3, "group end: seat 2's cards are gone after \(kind(event))")
    }
    check(game.phase == .gameEndPhase && game.displayOpponentHasWon, "group end: the end for seat 2")
}

/// One call puts both players over the limit: the lower score wins. Seen on the caller's own device, who made the
/// call, was beaten and lost: no message is loaded, the steps are the call's own.
@MainActor func bothOverTheLimit() async {
    let start = dealt(hands: [[16], [0, 2]], scores: [197, 195], current: 1)
    open(message(table: start, sender: 0), seat: 1)
    check(game.phase == .playPhase && game.canCallYanivForViewer, "both over: seat 1 can't call")
    let before = sent.count
    game.callYaniv()
    await settle()
    check(sent.count == before + 1, "both over: the call that ended the game sent \(sent.count - before) message(s)")
    check(game.table.isOver && game.table.winningSeat == 0 && game.table.scores == [201, 229], "both over: \(game.simResult)")
    showEverything { event in
        check(!game.isEliminated, "both over: the caller is told they are out and can keep watching after \(kind(event))")
    }
    check(game.phase == .gameEndPhase && game.displayOpponentHasWon, "both over: the caller's end of the game")
    check(game.gameOverCaption == nil, "both over: a game with a winner takes the standard caption")
    check(game.standingsLines.count == 3, "both over: the win screen doesn't say why a score over the limit won (\(game.standingsLines))")
    let last = sent.last.flatMap { try? JSONDecoder().decode(YanivV2GameState.self, from: $0) }
    check(last?.isWellFormed == true && last?.roundCaller == nil, "both over: the last message isn't well formed, or names a caller")
}

// MARK: - A player who changes their mind

/// Every tap of a turn, in the orders a player really takes them: the draw is dropped whenever the raised cards
/// stop being a discard, moves straight from one source to another, and is refused where there is nothing to take.
@MainActor func secondThoughts() async {
    let sevenOfHearts = card(19), eightOfHearts = card(20), nineOfHearts = card(21), sevenOfClubs = card(32), kingOfSpades = card(12)
    let start = dealt(hands: [[19, 20, 21, 32, 12], [0, 1, 2]], scores: [0, 0], current: 0)
    open(message(table: start, sender: 1), seat: 0)
    let pileCard = start.lastPlay[0]
    func refused(_ what: String, _ tap: () -> Void) {
        let buzzes = HapticManager.instance.errorCount
        let before = (game.selectedCardIDs, game.pendingSource, game.table)
        tap()
        check(HapticManager.instance.errorCount == buzzes + 1, "second thoughts: \(what) wasn't refused")
        check(game.selectedCardIDs == before.0 && game.pendingSource == before.1 && game.table == before.2, "second thoughts: \(what) changed something")
    }

    check(game.phase == .playPhase && game.selectionState == .nothing && game.turnPrompt != nil, "second thoughts: not the player's turn")
    refused("the deck with nothing raised") { game.chooseDrawSource(.stock) }

    game.toggleSelection(sevenOfHearts)
    check(game.selectionState == .combo && game.canChooseDrawSource, "second thoughts: one card isn't a discard")
    game.chooseDrawSource(.stock)
    check(game.pendingSource == .stock, "second thoughts: the deck wasn't chosen")

    // The 9 on the 7 is a run that still needs the 8: the draw is dropped, and only the 8 stays lit.
    game.toggleSelection(nineOfHearts)
    check(game.selectionState == .unfinishedRun, "second thoughts: 7 and 9 of hearts with the 8 in hand is \(game.selectionState)")
    check(game.pendingSource == nil, "second thoughts: the draw stayed armed for cards that are no discard")
    check(game.dimmedCardIDs == [sevenOfClubs.id, kingOfSpades.id], "second thoughts: dimmed \(game.dimmedCardIDs.sorted())")
    refused("the deck while the run is short") { game.chooseDrawSource(.stock) }

    game.toggleSelection(eightOfHearts)
    check(game.selectionState == .combo && game.layOrder.isEmpty, "second thoughts: 7-8-9 of hearts isn't a run")
    game.chooseDrawSource(.pickupFirst)
    check(game.pendingSource == .pickupFirst && game.pendingPickupCard == pileCard, "second thoughts: the pile's card wasn't chosen")
    game.chooseDrawSource(.stock)
    check(game.pendingSource == .stock, "second thoughts: the draw didn't move from the pile to the deck")
    game.chooseDrawSource(.stock)
    check(game.pendingSource == nil, "second thoughts: a second tap didn't take the draw back")
    refused("the far end of a one-card play") { game.chooseDrawSource(.pickupLast) }

    // Lowering a card of the run with the draw chosen leaves no discard, and no draw.
    game.chooseDrawSource(.pickupFirst)
    game.toggleSelection(eightOfHearts)
    check(game.selectedCardIDs == [sevenOfHearts.id, nineOfHearts.id] && game.pendingSource == nil, "second thoughts: lowering the 8 kept the draw")
    game.toggleSelection(nineOfHearts)
    check(game.selectionState == .combo && game.pendingSource == nil, "second thoughts: back to one card")

    // A pair, then a card that fits nothing: the draw goes, and comes back only when chosen again.
    game.toggleSelection(sevenOfClubs)
    check(game.selectionState == .combo, "second thoughts: two sevens aren't a set")
    game.chooseDrawSource(.stock)
    game.toggleSelection(kingOfSpades)
    check(game.selectionState == .noCombo && game.pendingSource == nil, "second thoughts: two sevens and a king are \(game.selectionState), draw \(String(describing: game.pendingSource))")
    game.toggleSelection(kingOfSpades)
    check(game.selectionState == .combo && game.pendingSource == nil, "second thoughts: the draw came back by itself")
    refused("Play with no draw chosen") { game.confirmDiscard() }

    game.chooseDrawSource(.pickupFirst)
    let before = sent.count
    game.confirmDiscard()
    await settle()
    check(sent.count == before + 1 && game.table.actor == 1, "second thoughts: the discard sent \(sent.count - before) message(s)")
    check(game.selectedCardIDs.isEmpty && game.pendingSource == nil, "second thoughts: the selection outlived the discard")
    check(game.table.lastPlay == [sevenOfHearts, sevenOfClubs], "second thoughts: the set doesn't lie as it was picked")
    check(Set(game.table.hands[0].map(\.id)) == [eightOfHearts.id, nineOfHearts.id, kingOfSpades.id, pileCard.id], "second thoughts: the hand after the turn")
    let summary = game.lastMoveSummary ?? ""
    check(summary.hasPrefix("Discarded 7 of Hearts") && summary.hasSuffix("7 of Clubs"), "second thoughts: the summary is \"\(summary)\"")
    showEverything()
    check(game.phase == .idlePhase, "second thoughts: the turn didn't end")
}

// MARK: - A round's results, once

/// A call that is beaten passes the turn, so it is sent at once, and for a player with assistive tech on the
/// extension closes on the send before the results panel. The next time they open the game the panel goes up,
/// once (from the step, if their own turn is played back; from what the device kept, if not), and never again.
@MainActor func resultsOfABeatenCall() async {
    let start = dealt(hands: [[0, 1], [13, 14]], scores: [0, 0], current: 0)
    open(message(table: start, sender: 1), seat: 0)
    let before = sent.count
    game.callYaniv()
    await settle()
    guard sent.count == before + 1, let data = sent.last, let move = try? JSONDecoder().decode(YanivV2GameState.self, from: data) else {
        check(false, "beaten call: it sent \(sent.count - before) message(s)")
        return
    }
    game.moveWasSent(data)
    check(move.table.scores == [33, 3] && move.table.actor == 1 && move.roundCaller == 0, "beaten call: scores \(move.table.scores), caller \(String(describing: move.roundCaller))")
    check(game.lastMoveSummary?.hasPrefix("Called Yaniv with 3, but") == true, "beaten call: the summary is \"\(game.lastMoveSummary ?? "")\"")
    check(!game.callAwaitingDiscard, "beaten call: a call that was sent still awaits a discard")

    // Nothing was shown before the extension closed. The player taps their own bubble.
    open(move, seat: 0)
    let first = showEverything()
    check(first == 1, "beaten call: the results went up \(first) time(s) on the next open")
    check(game.roundResultToShow == nil && game.phase == .idlePhase, "beaten call: results still owed after they were shown")
    open(move, seat: 0)
    let second = showEverything()
    check(second == 0, "beaten call: the results went up again (\(second)) on a later open")
}

/// The same call, with the extension closing while the results panel is up: the step that scored the round has
/// landed, so the turn is played back from the step after it, and the panel has not had its time. It is owed on the
/// next open, once, before the new round is dealt.
@MainActor func resultsOfABeatenCallClosedUnderThePanel() async {
    let start = dealt(hands: [[0, 1], [13, 14]], scores: [0, 0], current: 0)
    open(message(table: start, sender: 1), seat: 0)
    let before = sent.count
    game.callYaniv()
    await settle()
    guard sent.count == before + 1, let data = sent.last, let move = try? JSONDecoder().decode(YanivV2GameState.self, from: data) else {
        check(false, "closed under the panel: the call sent \(sent.count - before) message(s)")
        return
    }
    game.moveWasSent(data)
    check(showEverything(steps: 1, closingUnderPanel: true) == 0, "closed under the panel: a panel had its time before the extension closed")

    open(move, seat: 0)
    check(game.simQueuedStepCounts == [1] && game.pendingSteps.map { kind($0.step.event) } == ["roundBegan"],
          "closed under the panel: queued \(game.simQueuedStepCounts) \(game.pendingSteps.map { kind($0.step.event) })")
    check(game.roundResultToShow != nil, "closed under the panel: the results are lost (their step has landed, and nothing is owed)")
    var order: [String] = []
    if game.roundResultToShow != nil { order.append("results") }
    let reopened = showEverything { order.append(kind($0)) }
    check(reopened == 1 && order == ["results", "roundBegan"], "closed under the panel: \(reopened) panel(s), in the order \(order)")
    open(move, seat: 0)
    check(showEverything() == 0, "closed under the panel: the results went up again on a later open")
}

/// The same call when it never left the device: "Your move wasn't sent." is over the table while its steps go by.
/// The view puts no panel up under a notice, and nothing that comes after the panel goes on without it.
@MainActor func resultsOfABeatenCallThatWasNotSent() async {
    let start = dealt(hands: [[0, 1], [13, 14]], scores: [0, 0], current: 0)
    open(message(table: start, sender: 1), seat: 0)
    let before = sent.count
    game.callYaniv()
    await settle()
    guard sent.count == before + 1, let data = sent.last else { check(false, "not sent: the call sent \(sent.count - before) message(s)"); return }
    game.moveWasNotSent(data)
    check(game.hasUndeliveredMove, "not sent: no notice")
    // YanivGameView.runSteps under a notice: the step that scored the round lands, and the driver stops there.
    guard let scoring = game.pendingSteps.first else { check(false, "not sent: nothing of the call waits to be shown"); return }
    game.commitStep(id: scoring.id)
    check(kind(scoring.step.event) == "roundScored" && game.roundResultToShow != nil, "not sent: the results went by under the notice and are not owed")
    game.resendLastMove()
    await settle()
    guard sent.count == before + 2, let again = sent.last, let move = try? JSONDecoder().decode(YanivV2GameState.self, from: again) else {
        check(false, "not sent: sending again sent \(sent.count - before - 1) message(s)")
        return
    }
    game.moveWasSent(again)
    check(!game.hasUndeliveredMove && showEverything() == 1, "not sent: the results didn't go up once when the notice had gone")
    open(move, seat: 0)
    check(showEverything() == 0, "not sent: the results went up again on a later open")
}

/// A call that wins keeps the turn: nothing is sent until the caller's first discard of the next round. The
/// caller is told so, Skip still leaves the results to be shown, and all of it (the call, the cards raised since,
/// the draw chosen) comes back after the extension is closed and opened.
@MainActor func resultsOfACallThatWon() async {
    let start = dealt(hands: [[0, 1], [9, 10, 11]], scores: [0, 0], current: 0)
    let invite = message(table: start, sender: 1)
    open(invite, seat: 0)
    let before = sent.count
    game.callYaniv()
    await settle()
    check(sent.count == before && game.table.actor == 0 && game.table.roundNumber == 1, "won call: something was sent, or the caller doesn't begin the next round")
    check(game.callAwaitingDiscard, "won call: nothing says the call is still unsent")
    check(game.roundResultToShow == nil, "won call: a second panel is owed while the call's own step waits")

    game.skipPendingSteps()
    check(game.roundResultToShow != nil, "won call: Skip lost the round's results")
    check(game.phase == .playPhase && game.turnAnnouncements.contains(YanivManager.unsentCallNote), "won call: VoiceOver isn't told the call is unsent")
    check(showEverything() == 1 && game.roundResultToShow == nil, "won call: the skipped results didn't go up once")

    guard let raised = game.displayedHand.first else { check(false, "won call: no cards in the new round"); return }
    game.toggleSelection(raised)
    game.chooseDrawSource(.stock)
    game.saveMidTurnState(conversationID: "checks")
    open(invite, seat: 0)
    check(game.table.roundNumber == 1 && game.callAwaitingDiscard, "won call: the call didn't come back after closing")
    check(game.selectedCardIDs == [raised.id] && game.pendingSource == .stock, "won call: the raised card or the draw didn't come back")
    check(showEverything() == 0, "won call: results that had been shown went up again after closing")

    game.confirmDiscard()
    await settle()
    guard sent.count == before + 1, let move = sent.last.flatMap({ try? JSONDecoder().decode(YanivV2GameState.self, from: $0) }) else {
        check(false, "won call: the discard sent \(sent.count - before) message(s)")
        return
    }
    check(game.lastMoveSummary?.hasPrefix("Called Yaniv with 3 and won") == true, "won call: the summary is \"\(game.lastMoveSummary ?? "")\"")
    check(move.isWellFormed && move.roundCaller == 0 && move.replayedTurns().count == 1, "won call: the message doesn't name its caller or doesn't replay")
    check(!game.callAwaitingDiscard, "won call: still awaiting a discard after it was made")

    // The extension closes on that send for a player with VoiceOver on, before the discard has been shown. The
    // player could not discard while the call's steps were waiting, so those have been shown: the turn is played
    // back from its discard, and the results, which had their time when the call was made, don't come back.
    if let data = sent.last { game.moveWasSent(data) }
    open(move, seat: 0)
    check(game.simQueuedStepCounts == [2] && game.pendingSteps.map { kind($0.step.event) } == ["discarded", "drew"],
          "won call: played back as \(game.simQueuedStepCounts) \(game.pendingSteps.map { kind($0.step.event) })")
    let playedBack = showEverything()
    check(playedBack == 0 && game.roundResultToShow == nil, "won call: the results went up \(playedBack) time(s) when the turn was played back")
    check(game.phase == .idlePhase && !game.callAwaitingDiscard, "won call: the turn played back isn't over")
    open(move, seat: 0)
    check(showEverything() == 0, "won call: the results went up again on a later open")
}

/// The caller of a Yaniv that won leaves at every moment of the call's two steps: before either, under the results
/// panel, after it, after the new deal, and after pressing Skip before the panel was up. The call is in the
/// mid-turn stash, so the bubble they open again is a round behind what the device has on file until the stash is
/// back on the table. Wherever they left, the results have their time exactly once.
@MainActor func resultsOfACallThatWonLeftMidway() async {
    let moments: [(what: String, steps: Int, underPanel: Bool, skips: Bool)] = [
        ("before the call was shown", 0, false, false), ("under the results panel", 1, true, false), ("after the results panel", 1, false, false),
        ("after the new deal", 2, false, false), ("after Skip, before the panel was up", 0, false, true),
    ]
    for moment in moments {
        let start = dealt(hands: [[0, 1], [9, 10, 11]], scores: [0, 0], current: 0)
        let invite = message(table: start, sender: 1)
        open(invite, seat: 0)
        let before = sent.count
        game.callYaniv()
        await settle()
        guard sent.count == before, game.callAwaitingDiscard else { check(false, "left \(moment.what): the call was sent, or isn't waiting for its discard"); continue }
        var seen = 0
        if moment.skips { game.skipPendingSteps() } else { seen = showEverything(steps: moment.steps, closingUnderPanel: moment.underPanel) }
        let input = readable(game.simPendingInput)
        game.saveMidTurnState(conversationID: "checks")

        open(invite, seat: 0)
        check(game.table.roundNumber == 1 && game.callAwaitingDiscard, "left \(moment.what): the call didn't come back")
        check(input != "nothing picked" && readable(game.simPendingInput) == input, "left \(moment.what): held \(input), and now \(readable(game.simPendingInput))")
        check(game.pendingSteps.count == (moment.skips ? 0 : 2 - moment.steps), "left \(moment.what): \(game.pendingSteps.count) step(s) wait after reopening")
        let reopened = showEverything()
        check(seen + reopened == 1, "left \(moment.what): the results had their time \(seen) time(s) before closing and \(reopened) after")
        check(game.phase == .playPhase && game.roundResultToShow == nil, "left \(moment.what): the round the caller begins isn't theirs to play")
        game.saveMidTurnState(conversationID: "checks")
        open(invite, seat: 0)
        check(showEverything() == 0, "left \(moment.what): the results went up again on a later open")
    }
}

/// A game as its messages tell it: every turn played by the seat to act, and the message that seat sends.
@MainActor struct Script {
    private(set) var table: YanivTable
    private var turns: [(turn: SeatedTurn<YanivDecision>, start: YanivTable)] = []
    private var number = 9
    private var sender: Int
    private let sessionID = UUID()

    init(_ table: YanivTable, sender: Int) {
        self.table = table
        self.sender = sender
    }

    /// Plays decisions until the turn passes: the ones given, then a first card from the hand and one from the deck.
    mutating func play(_ decisions: [YanivDecision]) {
        guard let seat = table.actor else { check(false, "script: nobody is to act"); return }
        let start = table
        var made: [YanivDecision] = []
        var waiting = decisions
        repeat {
            let next = waiting.isEmpty ? YanivDecision.discardAndDraw(discard: [table.hands[seat][0]], source: .stock) : waiting.removeFirst()
            guard (try? table.apply(next, by: seat)) != nil else { check(false, "script: seat \(seat) can't play \(next)"); return }
            made.append(next)
        } while table.actor == seat
        turns.append((SeatedTurn(seat: seat, decisions: made), start))
        number += 1
        sender = seat
    }

    var message: YanivV2GameState {
        let carried = turns.suffix(YanivV2GameState.turnLimit(seatCount: table.playerCount))
        let seats = table.playerCount == 2 ? SeatedLobby.headToHeadSeats : Array(people.prefix(table.playerCount))
        return YanivV2GameState(sessionID: sessionID, turnNumber: number, seats: seats, seatCardBacks: nil, table: table,
                                turnStartTable: carried.first?.start, turns: carried.map(\.turn), senderSeat: sender, chatSize: max(3, table.playerCount + 1))
    }
}

/// A bubble tapped open (`arrives` false), or a message landing while the game is on screen. `seat` is nil for
/// someone in the chat with no seat. `relaunched`: the extension's process had ended in between.
@MainActor func open(_ script: Script, seat: Int?, relaunched: Bool = true, arrives: Bool = false) {
    let state = script.message
    guard let data = try? JSONEncoder().encode(state) else { check(false, "a message wouldn't encode"); return }
    if relaunched { game.simProcessWasKilled(on: 0) }
    game.loadState(from: data, isPlayersTurn: seat != state.senderSeat, localParticipantID: state.isHeadToHead ? UUID() : seat.map { people[$0] } ?? UUID(),
                   conversationID: "checks", isExplicitChange: !arrives)
    check(game.mySeat == seat && !game.loadFailed, "opened as seat \(String(describing: seat)), seated as \(String(describing: game.mySeat))")
}

/// Someone else's call, seen by the player it hands the turn to, by a player who isn't next, and by someone in the
/// chat with no seat; a call that won, one that was beaten, and one that ended the game. Whoever is watching leaves
/// before the call is shown, as its step lands, under the results panel, after the panel and after the new deal, and
/// comes back by the same message or by a later one, to a process that lived on or a new one. The results have their
/// time exactly once, before the next deal and before the end of the game, and never again.
@MainActor func resultsOfSomeoneElsesCall() {
    let low = [0, 1], high = [9, 10, 11], higher = [22, 23, 24], lowest = [52]
    let rounds: [(what: String, hands: [[Int]], scores: [Int])] = [
        ("2 seats, the call won", [high, low], [0, 0]), ("2 seats, the call was beaten", [lowest, low], [0, 0]),
        ("2 seats, the call won and halving left the scores as they were", [[9, 10, 11, 12, 22], low], [50, 0]),
        ("2 seats, the call ended the game", [high, low], [190, 150]),
        ("3 seats, the call won", [high, low, higher], [0, 0, 0]), ("3 seats, the call was beaten", [high, low, lowest], [0, 0, 0]),
        ("3 seats, the call put a player out", [high, low, higher], [190, 0, 0]),
        ("3 seats, the call ended the game", [[], low, high], [215, 50, 190]),
    ]
    let moments: [(what: String, steps: Int, underPanel: Bool)] = [
        ("before the call was shown", 0, false), ("under the results panel", 1, true), ("after the results panel", 1, false), ("after the new deal", 2, false),
    ]
    for round in rounds {
        let count = round.hands.count
        for viewer in [Int?.none, 0, 2] where viewer.map({ $0 < count }) ?? (count > 2) {
            for moment in moments {
                for later in 0..<3 {
                    for relaunched in [true, false] {
                        var script = Script(dealt(hands: round.hands, scores: round.scores, current: 1), sender: 0)
                        open(script, seat: viewer)
                        showEverything()
                        script.play([.callYaniv])
                        open(script, seat: viewer)
                        let what = "\(round.what), seen from \(viewer.map { "seat \($0)" } ?? "the chat"), left \(moment.what), \(later) turn(s) later\(relaunched ? ", relaunched" : "")"
                        check(game.pendingSteps.first.map { kind($0.step.event) } == "roundScored", "\(what): the call isn't the first thing shown")
                        let seen = showEverything(steps: moment.steps, closingUnderPanel: moment.underPanel)
                        check(seen == (moment.steps > 0 && !moment.underPanel ? 1 : 0), "\(what): \(seen) panel(s) before leaving")

                        // Turns that go by without this player: none if the game is over, or once it is theirs.
                        var went = 0
                        while went < later, let actor = script.table.actor, actor != viewer { script.play([]); went += 1 }
                        guard went == later else { continue }
                        open(script, seat: viewer, relaunched: relaunched)
                        var order: [String] = []
                        if game.roundResultToShow != nil { order.append("results") }
                        let reopened = showEverything { order.append(kind($0)) }
                        check(seen + reopened == 1, "\(what): the results had their time \(seen) time(s) before leaving and \(reopened) after")
                        if moment.underPanel {
                            check(order.first == "results" && order.dropFirst().first == (script.table.isOver ? "gameOver" : "roundBegan"),
                                  "\(what): came back in the order \(order)")
                        }
                        check(game.roundResultToShow == nil && game.unshownRound == nil, "\(what): results still owed")
                        check(script.table.isOver == (game.phase == .gameEndPhase), "\(what): the phase is \(game.phase)")
                        open(script, seat: viewer, relaunched: relaunched)
                        check(showEverything() == 0, "\(what): the results went up again on a later open")
                    }
                }
            }
        }
    }
}

/// The results panel is up when the next message lands: the table on screen is replaced under it, and the panel comes
/// back for its time, once, before what the message brings.
@MainActor func resultsWhenAMessageArrivesUnderThem() {
    for viewer in [Int?.none, 0] {
        var script = Script(dealt(hands: [[9, 10, 11], [0, 1], [52]], scores: [0, 0, 0], current: 1), sender: 0)
        open(script, seat: viewer)
        script.play([.callYaniv])
        open(script, seat: viewer)
        showEverything(steps: 1, closingUnderPanel: true)
        script.play([])
        open(script, seat: viewer, relaunched: false, arrives: true)
        check(game.turnNumber == script.message.turnNumber, "arriving: the message was ignored")
        var order: [String] = game.roundResultToShow == nil ? [] : ["results"]
        let shown = showEverything { order.append(kind($0)) }
        check(shown == 1 && order.prefix(2) == ["results", "roundBegan"], "arriving: \(shown) panel(s), in the order \(order)")
        open(script, seat: viewer)
        check(showEverything() == 0, "arriving: the results went up again on a later open")
    }
}

/// A later message can bring the next round's end as well: the player who begins it calls at once. The panel that was
/// left comes first, then the new round's. Seen by the caller of the first round (whose call was beaten), by someone
/// who only received both, and by someone who skips past both at once, who is shown the newest.
@MainActor func resultsOfTwoRoundsInARow() async {
    let hands = [[9, 10, 11], [0, 1], [52]]
    guard let seed = (UInt64(1)...400_000).first(where: { seed in
        var table = dealt(hands: hands, scores: [0, 0, 0], current: 1, seed: seed)
        guard (try? table.apply(.callYaniv, by: 1)) != nil, let next = table.actor else { return false }
        return table.canCallYaniv(forSeat: next)
    }) else { check(false, "two rounds: no deal lets the next player call at once"); return }
    for viewer in [1, 0] {
        for skips in [false, true] {
            var script = Script(dealt(hands: hands, scores: [0, 0, 0], current: 1, seed: seed), sender: 0)
            let what = "two rounds, seen from seat \(viewer)\(skips ? ", skipped" : "")"
            open(script, seat: viewer)
            script.play([.callYaniv])
            if viewer == 1 {
                let before = sent.count
                game.callYaniv()
                await settle()
                check(sent.count == before + 1, "\(what): the call wasn't sent")
                if let data = sent.last { game.moveWasSent(data) }
            } else {
                open(script, seat: viewer)
            }
            showEverything(steps: 1, closingUnderPanel: true)
            script.play([.callYaniv])
            open(script, seat: viewer)
            if skips {
                game.skipPendingSteps()
                let owed = game.roundResultToShow
                check(owed?.scoresAfter == script.table.scores, "\(what): after Skip the panel isn't the newest round's")
                open(script, seat: viewer) //closed before it came up
                check(showEverything() == 1, "\(what): the skipped results didn't go up once")
            } else {
                var scores: [[Int]] = []
                while true {
                    if let owed = game.roundResultToShow { scores.append(owed.scoresAfter); game.roundResultWasShown(owed); continue }
                    guard let pending = game.pendingSteps.first else { break }
                    game.commitStep(id: pending.id)
                }
                check(scores == [[30, 33, 0], script.table.scores], "\(what): the panels were \(scores)")
            }
            open(script, seat: viewer)
            check(showEverything() == 0, "\(what): results went up again on a later open")
        }
    }
}

/// The process ends without a word (nothing is saved on the way out) while a call that won waits for its caller's
/// discard: what had been shown of it, the results included, isn't shown again, and what hadn't been is.
@MainActor func resultsAfterACrash() async {
    for (steps, underPanel) in [(0, false), (1, true), (1, false), (2, false)] {
        let invite = message(table: dealt(hands: [[0, 1], [9, 10, 11]], scores: [0, 0], current: 0), sender: 1)
        open(invite, seat: 0)
        game.callYaniv()
        await settle()
        let seen = showEverything(steps: steps, closingUnderPanel: underPanel)
        open(invite, seat: 0)
        check(game.callAwaitingDiscard && game.pendingSteps.count == 2 - steps, "crash after \(steps) step(s): \(game.pendingSteps.count) wait")
        let after = showEverything()
        check(seen + after == 1, "crash after \(steps) step(s): the results had their time \(seen) time(s) before and \(after) after")
        open(invite, seat: 0)
        check(showEverything() == 0 && game.phase == .playPhase, "crash after \(steps) step(s): the results went up again on a later open")
    }
    // The same after Skip, whose results are kept.
    let invite = message(table: dealt(hands: [[0, 1], [9, 10, 11]], scores: [0, 0], current: 0), sender: 1)
    open(invite, seat: 0)
    game.callYaniv()
    await settle()
    game.skipPendingSteps()
    open(invite, seat: 0)
    check(game.pendingSteps.isEmpty && showEverything() == 1, "crash after Skip: the skipped results didn't go up once, without the steps")
    open(invite, seat: 0)
    check(showEverything() == 0, "crash after Skip: the results went up again on a later open")
}

// MARK: - What VoiceOver is told about the player's own steps

/// A turn played back from a message can be the player's own (their extension closed on the send). Its steps
/// must not be narrated as another seat's.
@MainActor func ownStepsAreNotSomeoneElses() {
    let table = dealt(hands: [[0, 1, 2], [9, 10, 11]], scores: [0, 0], current: 1)
    open(message(table: table, sender: 0), seat: 0)
    let mine = card(5), theirs = card(6)
    let discarded = YanivManager.discardedText([theirs])
    check(game.announcements(for: YanivStep(event: .discarded(seat: 0, cards: [mine]), after: table)).isEmpty, "narration: the player's own discard is announced")
    check(game.announcements(for: YanivStep(event: .discarded(seat: 1, cards: [theirs]), after: table)).contains { $0.hasSuffix(discarded) && $0 != discarded },
          "narration: the opponent's discard isn't announced under its seat's name")
    check(game.announcements(for: YanivStep(event: .drew(seat: 0, source: .pickupFirst, card: mine), after: table)).isEmpty, "narration: the player's own pickup is announced")
    check(game.announcements(for: YanivStep(event: .drew(seat: 0, source: .stock, card: mine), after: table)).count == 1, "narration: the card the player drew isn't announced")
    let result = YanivRoundResult(callerSeat: 0, isAsaf: false, handTotals: [3, 30], deltas: [0, 30], scoresAfter: [0, 30], halved: [], newlyEliminated: [], nextStarter: 0)
    let own = game.announcements(for: YanivStep(event: .roundScored(result), after: table))
    check(own == [YanivManager.callHeadline(callerSeat: 0, playerCount: 2, viewerSeat: 0)], "narration: the player's own call is announced as \(own)")
}

/// The player's own turn, played back from the first step they had not been shown (none, or the discard): what
/// VoiceOver is handed over the two sittings names each step once, as the player's own, and the turn's queue never
/// holds a step it had already shown.
@MainActor func ownTurnPlayedBack() async {
    for shownBeforeClosing in 0..<2 {
        let start = dealt(hands: [[19, 20, 30, 40, 12], [0, 1, 2]], scores: [0, 0], current: 0)
        open(message(table: start, sender: 1), seat: 0)
        game.toggleSelection(card(19))
        game.chooseDrawSource(.stock)
        let before = sent.count
        game.confirmDiscard()
        await settle()
        guard sent.count == before + 1, let data = sent.last, let move = try? JSONDecoder().decode(YanivV2GameState.self, from: data) else {
            check(false, "own turn: the discard sent \(sent.count - before) message(s)")
            continue
        }
        game.moveWasSent(data)
        YanivManager.simForgetSpoken()
        showEverything(steps: shownBeforeClosing)

        open(move, seat: 0)
        let waiting = Array(["discarded", "drew"].dropFirst(shownBeforeClosing))
        check(game.simQueuedTurns == [move.turnNumber] && game.simQueuedStepCounts == [waiting.count] && game.pendingSteps.map { kind($0.step.event) } == waiting,
              "own turn, \(shownBeforeClosing) step(s) shown: played back as \(game.simQueuedStepCounts) \(game.pendingSteps.map { kind($0.step.event) })")
        showEverything()
        let said = YanivManager.simSpoken
        check(said.count == 1 && said.first?.hasPrefix("You drew ") == true, "own turn, \(shownBeforeClosing) step(s) shown: VoiceOver was handed \(said)")
        open(move, seat: 0)
        check(game.pendingSteps.isEmpty, "own turn, \(shownBeforeClosing) step(s) shown: shown again on a later open")
    }
}

seatNamesAreTotal()
doctoredTurnSeat()
loserOfTheLastRound()
outWhileTheGameGoesOn()
lastRoundOfAGroup()
await bothOverTheLimit()
await secondThoughts()
await resultsOfABeatenCall()
await resultsOfABeatenCallClosedUnderThePanel()
await resultsOfABeatenCallThatWasNotSent()
await resultsOfACallThatWon()
await resultsOfACallThatWonLeftMidway()
resultsOfSomeoneElsesCall()
resultsWhenAMessageArrivesUnderThem()
await resultsOfTwoRoundsInARow()
await resultsAfterACrash()
ownStepsAreNotSomeoneElses()
await ownTurnPlayedBack()

print("\(checks) checks, \(failures) failures")
print(failures == 0 ? "manager checks PASSED" : "manager checks FAILED")
exit(failures == 0 ? 0 : 1)
