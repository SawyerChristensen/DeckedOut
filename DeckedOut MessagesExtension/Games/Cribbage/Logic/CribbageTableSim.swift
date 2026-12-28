//
//  CribbageTableSim.swift
//  DeckedOut
//
//  Lets the table testers play a Cribbage table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Cribbage knows.
//

#if DEBUG
import Foundation

extension CribbageManager: TableSimPlayable {
    /// One tap, through the functions the views call. On a discard turn: a card picked, taken back or swapped, then
    /// Crib. During the play: a card raised and then played (the second tap, the Play button and the pile all end in
    /// `playRaisedCard` or `play`), or played in one step as assistive tech does.
    ///
    /// Now and then it first makes taps the game has to refuse, and a tap that was taken is made again at once, as
    /// a double tap would. A refusal is not an action, so the real tap follows in the same call. If the game takes
    /// what it should have refused, the answer starts "BUG: " and the testers fail the game on it.
    func simAutoplay() -> String? {
        if SimRandom.chance(1, in: 3), let taken = simRefusedTaps() { return "BUG: \(taken)" }

        switch phase {
        case .discardPhase:
            // Picks one card per tap, as a player does, and now and then taps another card with the pick already
            // full (which takes a picked card back, or swaps the oldest pick out) before confirming.
            if selectedForCrib.count < cardsToDiscard || SimRandom.chance(1, in: 5) {
                guard let card = SimRandom.pick(displayedPlayerHand) else { return nil }
                let wasPicked = selectedForCrib.contains(card)
                toggleCribSelection(card)
                return "\(wasPicked ? "took back" : "picked") \(card.rank) of \(card.suit) for the crib"
            }
            let cards = selectedForCrib
            confirmCribDiscard()
            guard Array(table.crib.suffix(cards.count)) == cards else {
                return "BUG: Crib was pressed with \(Self.simNames(cards)) picked, and the crib ends in \(Self.simNames(Array(table.crib.suffix(cards.count))))"
            }
            if SimRandom.chance(1, in: 3), simTakesAgain({ confirmCribDiscard() }) { return "BUG: a second press of Crib was taken as well" }
            return "discarded \(Self.simNames(cards)) to the crib"
        case .playPhase:
            // The two taps a player makes, a card raised and then played (now and then with another raised in
            // between), or the single step assistive tech takes.
            let turn = turnNumber
            if canPlayRaisedCard, let raised = displayedPlayerHand.first(where: { $0.id == raisedCardID }), !SimRandom.chance(1, in: 6) {
                playRaisedCard()
                guard simDidPlay(raised, sinceTurn: turn) else { return "BUG: the raised \(raised.rank) of \(raised.suit) could be played and was refused" }
                if SimRandom.chance(1, in: 3), simTakesAgain({ playRaisedCard() }) { return "BUG: a second tap on the pile played another card" }
                return "played the raised \(raised.rank) of \(raised.suit)"
            }
            guard let card = SimRandom.pick(displayedPlayerHand.filter { playableCardIDs.contains($0.id) }) else { return nil }
            if SimRandom.chance(1, in: 2) {
                raise(card)
                return "raised \(card.rank) of \(card.suit)"
            }
            play(card)
            guard simDidPlay(card, sinceTurn: turn) else { return "BUG: \(card.rank) of \(card.suit) could be played and was refused" }
            if SimRandom.chance(1, in: 3), simTakesAgain({ play(card) }) { return "BUG: \(card.rank) of \(card.suit) was played twice" }
            return "played \(card.rank) of \(card.suit)"
        case .idlePhase:
            // Waiting for the turn while the crib is still being filled, a seat may pick its crib cards ahead
            // (SPEC A13). That is no decision and sends nothing, and the testers read any answer from a seat the
            // game isn't waiting on as acting out of turn, so the pick is made and nothing is answered.
            if canSelectCribCards, SimRandom.chance(1, in: 2), let card = SimRandom.pick(displayedPlayerHand) {
                toggleCribSelection(card)
            }
            return nil
        default:
            return nil
        }
    }

    /// Taps the views can make that the game has to refuse, whoever's turn it is. Says what was taken, if anything was.
    private func simRefusedTaps() -> String? {
        let tableBefore = table, turnBefore = turnNumber, decisionsBefore = turnDecisions.count
        let pickedBefore = selectedForCrib, raisedBefore = raisedCardID
        var tried: [String] = []

        // The pile takes taps in every phase: with no playable card raised, nothing is played.
        if !canPlayRaisedCard {
            playRaisedCard()
            tried.append("the pile with nothing to play")
        }
        // Crib, before the pick is complete or when the discard isn't this seat's to make (a pick made while waiting
        // can be complete long before the turn comes).
        if !canConfirmCribDiscard {
            confirmCribDiscard()
            tried.append("Crib in \(phase) with \(selectedForCrib.count) of \(cardsToDiscard) picked")
        }
        // A card that can't be played, tapped or activated in one step (VoiceOver, Voice Control): it would take the
        // count past 31, or it is not this seat's turn at all.
        if displayTable.phase != .discarding, let card = SimRandom.pick(displayedPlayerHand.filter({ !playableCardIDs.contains($0.id) })) {
            if SimRandom.chance(1, in: 2) { raise(card) } else { play(card) }
            tried.append("\(card.rank) of \(card.suit), which can't be played")
        }
        // A card tapped during the discard by a seat with nothing left to pick (it has discarded, or its last move is still unsent).
        if displayTable.phase == .discarding, !canSelectCribCards, let card = SimRandom.pick(displayedPlayerHand) {
            toggleCribSelection(card)
            tried.append("\(card.rank) of \(card.suit) for a crib this seat can't pick for")
        }

        let unchanged = table == tableBefore && turnNumber == turnBefore && turnDecisions.count == decisionsBefore
            && selectedForCrib == pickedBefore && raisedCardID == raisedBefore
        return unchanged ? nil : "a tap the game has to refuse was taken (tried: \(tried.joined(separator: "; ")))"
    }

    /// The tap just taken, made again at once. True if the game took it a second time.
    private func simTakesAgain(_ tap: () -> Void) -> Bool {
        let tableBefore = table, turnBefore = turnNumber, decisionsBefore = turnDecisions.count
        tap()
        return table != tableBefore || turnNumber != turnBefore || turnDecisions.count != decisionsBefore
    }

    /// The card went down: it is the turn's newest decision, or the turn has been sent with it.
    private func simDidPlay(_ card: Card, sinceTurn turn: Int) -> Bool {
        turnDecisions.last == .play(card) || turnNumber == turn + 1
    }

    private static func simNames(_ cards: [Card]) -> String {
        cards.map { "\($0.rank) of \($0.suit)" }.joined(separator: " and ")
    }

    var simResult: String { "winner=\(table.winningTeam.map(String.init) ?? "-") scores=\(table.scores)" }

    var simSummary: String {
        "cribbage turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) hand=\(table.handNumber) dealer=\(table.dealer) actor=\(table.actor.map(String.init) ?? "-") count=\(table.count) scores=\(table.scores) picked=\(selectedForCrib.count) raised=\(raisedCardID.map(String.init) ?? "-") pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase)"
    }
}
#endif
