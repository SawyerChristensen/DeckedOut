import Foundation

// One person, two devices, a two-person chat: `game` is the device left open while the same player moves on the
// other one. See run.sh.

let game = IdiotManager.shared
let me = UUID()
var failures = 0
var checks = 0

func check(_ condition: Bool, _ what: String) {
    checks += 1
    if !condition {
        failures += 1
        print("  FAILED: \(what)")
    }
}

func name(_ card: Card) -> String { "\(card.rank)-\(card.suit)" }

/// A head-to-head message as the table harness's chats send them.
func message(_ session: UUID, turn: Int, table: IdiotTable, start: IdiotTable? = nil, turns: [SeatedTurn<IdiotDecision>] = [], sender: Int) -> Data {
    let envelope = SeatedEnvelope<IdiotTable>(sessionID: session, turnNumber: turn, seats: SeatedLobby.headToHeadSeats, seatCardBacks: nil,
                                              table: table, turnStartTable: start, turns: turns, senderSeat: sender, chatSize: 2)
    precondition(envelope.isWellFormed)
    return try! JSONEncoder().encode(envelope)
}

/// Opening a bubble (`opened`), or a message arriving for the game on screen.
func deliver(_ data: Data, fromMe: Bool, opened: Bool = false) {
    game.loadState(from: data, isPlayersTurn: !fromMe, localParticipantID: me, conversationID: "", isExplicitChange: opened)
    while let first = game.pendingSteps.first { game.commitStep(id: first.id) }
}

/// The lowest plain card the pile takes, or the pile.
func lowestPlay(_ table: IdiotTable, _ seat: Int) -> IdiotDecision {
    let plain = table.legalCards(forSeat: seat).filter { !IdiotTable.isSpecial($0.rank) }
    return plain.min { idiotStrength($0.rank) < idiotStrength($1.rank) }.map { .play([$0]) } ?? .pickUp
}

/// A table at seat 0's turn that `wanted` accepts, with the turn number its message would carry.
func position(variant: IdiotVariant, where wanted: (IdiotTable) -> Bool) -> (table: IdiotTable, turn: Int) {
    for seed in UInt64(1)...400 {
        var table = IdiotTable.newGame(playerCount: 2, seed: seed, variant: variant)
        _ = try! table.apply(.ready, by: 0)
        _ = try! table.apply(.ready, by: 1)
        var turn = 2
        while let actor = table.actor, turn < 60 {
            if actor == 0, wanted(table) { return (table, turn) }
            var next = table
            _ = try! next.apply(lowestPlay(table, actor), by: actor)
            if next.actor != actor { turn += 1 }
            table = next
        }
    }
    fatalError("no such position in 400 deals")
}

/// Seat 0's move, then seat 1's lowest answer: the tables and decisions of both turns.
func exchange(from start: IdiotTable, mine: IdiotDecision) -> (afterMine: IdiotTable, afterTheirs: IdiotTable, theirs: IdiotDecision)? {
    var afterMine = start
    guard (try? afterMine.apply(mine, by: 0)) != nil, afterMine.actor == 1 else { return nil }
    let theirs = lowestPlay(afterMine, 1)
    var afterTheirs = afterMine
    guard (try? afterTheirs.apply(theirs, by: 1)) != nil, afterTheirs.actor == 0 else { return nil }
    return (afterMine, afterTheirs, theirs)
}

// MARK: A raised card that was played on the other device

for replyOnly in [false, true] {
    print("raised card, played on the other device\(replyOnly ? " (only the reply reaches this one)" : "")")
    let start = position(variant: .idiot) { table in
        !table.pile.isEmpty && !table.mustPickUp(forSeat: 0) && exchange(from: table, mine: lowestPlay(table, 0)) != nil
    }
    let mine = lowestPlay(start.table, 0)
    let next = exchange(from: start.table, mine: mine)!
    guard case .play(let played) = mine else { fatalError() }
    let session = UUID()
    deliver(message(session, turn: start.turn, table: start.table, sender: 1), fromMe: false, opened: true)
    game.tap(played[0], zone: game.viewerZone!)
    check(game.selectedCards == played, "the card is raised to begin with")
    if !replyOnly {
        deliver(message(session, turn: start.turn + 1, table: next.afterMine, start: start.table, turns: [SeatedTurn(seat: 0, decisions: [mine])], sender: 0), fromMe: true)
        check(game.selectedCards.isEmpty, "nothing stays raised once the move has been made elsewhere")
    }
    deliver(message(session, turn: start.turn + 2, table: next.afterTheirs, start: start.table,
                    turns: [SeatedTurn(seat: 0, decisions: [mine]), SeatedTurn(seat: 1, decisions: [next.theirs])], sender: 1), fromMe: false)
    check(game.phase == .playPhase, "it is this player's turn again")
    check(!game.displayedPlayerHand.contains(played[0]), "the card played elsewhere has left the hand")
    check(game.selectedCards.isEmpty, "no card is raised that the hand no longer holds (raised: \(game.selectedCards.map(name)))")
}

// MARK: A raised card that is still there to play

do {
    print("raised card, another one played on the other device")
    var found: (start: (table: IdiotTable, turn: Int), kept: Card, mine: IdiotDecision)? = nil
    let start = position(variant: .idiot) { table in
        let plain = table.legalCards(forSeat: 0).filter { !IdiotTable.isSpecial($0.rank) }.sorted { idiotStrength($0.rank) < idiotStrength($1.rank) }
        guard let low = plain.first, let high = plain.last, low.rank != high.rank, !table.pile.isEmpty,
              let next = exchange(from: table, mine: .play([low])),
              next.afterTheirs.legalCards(forSeat: 0).contains(high) else { return false }
        return true
    }
    let plain = start.table.legalCards(forSeat: 0).filter { !IdiotTable.isSpecial($0.rank) }.sorted { idiotStrength($0.rank) < idiotStrength($1.rank) }
    found = (start, plain.last!, .play([plain.first!]))
    let next = exchange(from: start.table, mine: found!.mine)!
    let session = UUID()
    deliver(message(session, turn: start.turn, table: start.table, sender: 1), fromMe: false, opened: true)
    game.tap(found!.kept, zone: game.viewerZone!)
    check(game.selectedCards == [found!.kept], "the card is raised to begin with")
    deliver(message(session, turn: start.turn + 2, table: next.afterTheirs, start: start.table,
                    turns: [SeatedTurn(seat: 0, decisions: [found!.mine]), SeatedTurn(seat: 1, decisions: [next.theirs])], sender: 1), fromMe: false)
    check(game.selectedCards == [found!.kept], "a raised card that can still be played stays raised")
    let pile = game.table.pile.count
    game.confirmSelection()
    check(game.table.pile.last == found!.kept || game.table.pile.count != pile, "and Play plays it")
}

// MARK: Vändtia's Pick up, armed, then the game moves on

for replyOnly in [false, true] {
    print("armed Pick up, then a move on the other device\(replyOnly ? " (only the reply reaches this one)" : "")")
    let start = position(variant: .vandtia) { table in
        guard !table.pile.isEmpty, !table.mustPickUp(forSeat: 0), table.canPickUp(forSeat: 0),
              let next = exchange(from: table, mine: lowestPlay(table, 0)) else { return false }
        return !next.afterTheirs.pile.isEmpty && !next.afterTheirs.mustPickUp(forSeat: 0) && next.afterTheirs.canPickUp(forSeat: 0)
    }
    let mine = lowestPlay(start.table, 0)
    let next = exchange(from: start.table, mine: mine)!
    let session = UUID()
    deliver(message(session, turn: start.turn, table: start.table, sender: 1), fromMe: false, opened: true)
    game.pickUp()
    check(game.isPickUpArmed && game.table.pile.count == start.table.pile.count, "the first tap arms the button and takes nothing")
    if !replyOnly {
        deliver(message(session, turn: start.turn + 1, table: next.afterMine, start: start.table, turns: [SeatedTurn(seat: 0, decisions: [mine])], sender: 0), fromMe: true)
        check(!game.isPickUpArmed, "the button is no longer armed once the move has been made elsewhere")
    }
    deliver(message(session, turn: start.turn + 2, table: next.afterTheirs, start: start.table,
                    turns: [SeatedTurn(seat: 0, decisions: [mine]), SeatedTurn(seat: 1, decisions: [next.theirs])], sender: 1), fromMe: false)
    check(game.phase == .playPhase && game.canPickUp && !game.mustPickUp, "it is this player's turn again, with a pile to take by choice")
    check(!game.isPickUpArmed, "the button is not armed for a pile it was never tapped on")
    let pile = game.table.pile.count
    let hand = game.table.hands[0].count
    game.pickUp()
    check(game.table.pile.count == pile && game.table.hands[0].count == hand && game.isPickUpArmed, "one tap takes nothing: it only arms the button again")
    game.pickUp()
    check(game.table.pile.isEmpty && game.table.hands[0].count == hand + pile, "the second tap takes the pile")
}

// MARK: The swap turn

do {
    print("swap turn: collapse and expand")
    let table = IdiotTable.newGame(playerCount: 2, seed: 3)
    let session = UUID()
    let invite = message(session, turn: 0, table: table, sender: 1)
    deliver(invite, fromMe: false, opened: true)
    check(game.phase == .swapPhase, "the invited player swaps first")
    let first = game.displayedPlayerHand[0]
    game.tap(first, zone: .hand)
    check(game.swapPick?.card == first, "a hand card is picked")
    game.saveMidTurnState(conversationID: "")
    deliver(invite, fromMe: false, opened: true)
    check(game.swapPick == IdiotManager.SwapPick(card: first, zone: .hand), "the picked card is still picked after a collapse and expand")

    let up = game.displayedPlayerFaceUp[1]
    game.tap(up, zone: .faceUp)
    check(game.swapPick == nil && game.displayedPlayerFaceUp.contains(first) && game.displayedPlayerHand.contains(up), "the two cards changed places")
    let second = game.displayedPlayerFaceUp[0]
    game.tap(second, zone: .faceUp)
    game.saveMidTurnState(conversationID: "")
    deliver(invite, fromMe: false, opened: true)
    check(game.displayedPlayerFaceUp.contains(first) && game.displayedPlayerHand.contains(up), "the rearrangement is kept over a collapse and expand")
    check(game.swapPick == IdiotManager.SwapPick(card: second, zone: .faceUp), "and so is the card picked from the face-up row")

    print("swap turn: Ready said on the other device")
    var ready = table
    _ = try! ready.apply(.ready, by: 0)
    deliver(message(session, turn: 1, table: ready, start: table, turns: [SeatedTurn(seat: 0, decisions: [.ready])], sender: 0), fromMe: true)
    check(game.swapPick == nil && game.swapArrangement == nil, "nothing stays picked or rearranged once the swap turn has ended elsewhere")
    check(game.displayedPlayerHand.sorted { $0.id < $1.id } == ready.hands[0].sorted { $0.id < $1.id }, "the hand shown is the hand as it was sent")
}

// MARK: Raised cards over a collapse and expand

do {
    print("raised card and armed Pick up: collapse and expand")
    let start = position(variant: .vandtia) { table in !table.pile.isEmpty && !table.mustPickUp(forSeat: 0) && table.canPickUp(forSeat: 0) }
    guard case .play(let cards) = lowestPlay(start.table, 0) else { fatalError() }
    let bubble = message(UUID(), turn: start.turn, table: start.table, sender: 1)
    deliver(bubble, fromMe: false, opened: true)
    game.tap(cards[0], zone: game.viewerZone!)
    game.saveMidTurnState(conversationID: "")
    deliver(bubble, fromMe: false, opened: true)
    check(game.selectedCards == cards, "a raised card is still raised after a collapse and expand")
    game.pickUp()
    check(game.isPickUpArmed, "Pick up is armed")
    game.saveMidTurnState(conversationID: "")
    deliver(bubble, fromMe: false, opened: true)
    check(!game.isPickUpArmed && game.table.pile.count == start.table.pile.count, "an armed Pick up is not: it asks again")
}

print(failures == 0 ? "input probe PASSED (\(checks) checks)" : "input probe FAILED: \(failures) of \(checks) checks")
exit(failures == 0 ? 0 : 1)
