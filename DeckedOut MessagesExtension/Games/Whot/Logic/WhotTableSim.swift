//
//  WhotTableSim.swift
//  DeckedOut
//
//  Lets the table testers play a Whot table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Whot knows.
//

#if DEBUG
import Foundation

extension WhotManager: TableSimPlayable {
    /// One tap that does something, as the hand, the shape picker, the mode bar, the market and the felt make them:
    /// raising a card, lowering it again (by the card or by the felt), changing one's mind, naming a shape for a
    /// Whot (a last card needs none), Play, Draw.
    ///
    /// Now and then it first makes a tap the game has to refuse: a card the pile doesn't allow, Play with nothing
    /// raised or before a shape is named, Draw while a card can be played, a shape with no Whot raised, a second
    /// Play or Draw on the heels of the first, and anything at all while the game isn't waiting on this player.
    /// A refused tap is not an action, so the call goes on to a real one. A tap that was taken is a bug, and the
    /// answer then starts with "BUG: ", which fails the game in the table harness.
    func simAutoplay() -> String? {
        guard phase == .playPhase else { return simTapsWhileNotDeciding() }
        let hand = displayedHand
        let legal = hand.filter { legalCardIDs.contains($0.id) }
        var refused: [String] = []

        if let unplayable = SimRandom.pick(hand.filter { !legalCardIDs.contains($0.id) }), SimRandom.chance(1, in: 8) {
            if let bug = simRefuses("a tap on \(Self.simName(unplayable)), which the pile doesn't allow", { selectCard(unplayable) }) { return bug }
            refused.append("tapped \(Self.simName(unplayable)), which can't be played")
        }
        if !mustDrawForViewer, SimRandom.chance(1, in: 10) {
            if let bug = simRefuses("Draw with a card to play", { drawCard() }) { return bug }
            refused.append("tapped Draw with a card to play")
        }
        if selectedCard?.isWhot != true, let suit = SimRandom.pick(WhotSuit.allCases), SimRandom.chance(1, in: 12) {
            if let bug = simRefuses("a shape named with no Whot raised", { chooseCalledSuit(suit) }) { return bug }
            refused.append("named \(suit.stringValue) with no Whot raised")
        }
        if !canConfirmPlay, SimRandom.chance(1, in: 8) {
            let what = selectedCard == nil ? "Play with nothing raised" : "Play before a shape is named"
            if let bug = simRefuses(what, { confirmPlay() }) { return bug }
            refused.append("tapped \(what)")
        }
        let note = refused.isEmpty ? "" : " (refused first: \(refused.joined(separator: "; ")))"

        if let raised = selectedCard {
            if SimRandom.chance(1, in: 12) {
                if SimRandom.chance(1, in: 2) {
                    selectCard(raised)
                    return "lowered \(Self.simName(raised))\(note)"
                }
                cancelSelection()
                return "tapped the felt, lowering \(Self.simName(raised))\(note)"
            }
            if let other = SimRandom.pick(legal.filter { $0.id != raised.id }), SimRandom.chance(1, in: 10) {
                selectCard(other)
                return "raised \(Self.simName(other)) instead\(note)"
            }
            if raisedCardNeedsShape, pendingCalledSuit == nil {
                guard let suit = SimRandom.pick(WhotSuit.allCases) else { return nil }
                chooseCalledSuit(suit)
                return "named \(suit.stringValue)\(note)"
            }
            if raisedCardNeedsShape, let suit = SimRandom.pick(WhotSuit.allCases), SimRandom.chance(1, in: 8) {
                chooseCalledSuit(suit)
                return "named \(suit.stringValue) instead\(note)"
            }
            let called = raisedCardNeedsShape ? pendingCalledSuit : nil
            confirmPlay()
            if let bug = simSecondTap(after: "Play") { return bug }
            return "played \(Self.simName(raised))\(called.map { " calling \($0.stringValue)" } ?? "")\(note)"
        }

        if mustDrawForViewer {
            let amount = displayTable.drawAmount
            drawCard()
            if let bug = simSecondTap(after: "Draw") { return bug }
            return "drew \(amount)\(note)"
        }
        guard let card = SimRandom.pick(legal) else { return nil }
        selectCard(card)
        return "raised \(Self.simName(card))\(note)"
    }

    /// Everything a tap could change, to tell a refused tap from one that was taken.
    private struct SimSnapshot: Equatable {
        let table: WhotTable
        let turn: Int
        let decisions: [WhotDecision]
        let waiting: Int
        let raised: WhotCard?
        let shape: WhotSuit?
    }

    private var simSnapshot: SimSnapshot {
        SimSnapshot(table: table, turn: turnNumber, decisions: turnDecisions, waiting: pendingSteps.count, raised: selectedCard, shape: pendingCalledSuit)
    }

    /// Makes a tap the game has to refuse. Nil if it did; otherwise the line that reports it.
    private func simRefuses(_ what: String, _ tap: () -> Void) -> String? {
        let before = simSnapshot
        tap()
        return simSnapshot == before ? nil : "BUG: the game took \(what)"
    }

    /// The turn's real Play or Draw has just been tapped: now and then a second tap follows before the first has
    /// landed (a double tap), on the same button, the market or a card. None of them may do anything.
    private func simSecondTap(after button: String) -> String? {
        guard SimRandom.chance(1, in: 4) else { return nil }
        if let bug = simRefuses("a second \(button) while the first was landing", { button == "Play" ? confirmPlay() : drawCard() }) { return bug }
        if let bug = simRefuses("Draw while a move was landing", { drawCard() }) { return bug }
        if let card = SimRandom.pick(displayedHand), let bug = simRefuses("a tap on \(Self.simName(card)) while a move was landing", { selectCard(card) }) { return bug }
        return nil
    }

    /// Not this player's decision: someone else's, an animation still running, a lobby, a finished game, or no
    /// seat at all. The hand and the market are on screen all the same, so now and then they are tapped, with the
    /// buttons a moment ago's turn left behind. Nothing may come of it, and there is nothing to do: nil.
    private func simTapsWhileNotDeciding() -> String? {
        guard SimRandom.chance(1, in: 3) else { return nil }
        let state = "while the game wasn't waiting on this player (\(phase))"
        if let card = SimRandom.pick(displayedHand), let bug = simRefuses("a tap on \(Self.simName(card)) \(state)", { selectCard(card) }) { return bug }
        if let bug = simRefuses("a tap on Draw \(state)", { drawCard() }) { return bug }
        if let bug = simRefuses("a tap on Play \(state)", { confirmPlay() }) { return bug }
        if let suit = SimRandom.pick(WhotSuit.allCases), let bug = simRefuses("a shape named \(state)", { chooseCalledSuit(suit) }) { return bug }
        return nil
    }

    private static func simName(_ card: WhotCard) -> String {
        card.suit.map { "\($0.stringValue) \(card.number)" } ?? "Whot"
    }

    var simResult: String { "winner=\(table.winningSeat.map(String.init) ?? "-") hands=\(table.hands.map(\.count)) totals=\((0..<table.playerCount).map { table.handTotal(forSeat: $0) })" }

    var simSummary: String {
        "whot turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) actor=\(table.actor.map(String.init) ?? "-") hands=\(table.hands.map(\.count)) stock=\(table.stock.count) owed=\(table.pendingPenalty?.amount ?? 0) raised=\(selectedCard.map(Self.simName) ?? "-") pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase) headToHead=\(is1v1)"
    }
}
#endif
