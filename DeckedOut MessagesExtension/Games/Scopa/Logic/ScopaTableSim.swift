//
//  ScopaTableSim.swift
//  DeckedOut
//
//  Lets the table testers play a Scopa table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Scopa knows.
//

#if DEBUG
import Foundation

extension ScopaManager: TableSimPlayable {
    /// One tap, as the hand, the table and the Play button take them: closing a round's results, raising a card,
    /// raising another or putting it back, picking the table cards of a capture one by one, taking one back,
    /// changing over to another capture, and Play. Now and then a tap the game has to refuse comes first (a table
    /// card or Play with nothing raised, a table card no capture includes, Play before the capture is complete)
    /// or straight after (Play twice, the hand and the table again while the card is still on its way), and
    /// whenever the play isn't this player's, a card of the hand, a table card and Play are tapped anyway.
    /// A refused tap is not an action: the call goes on to a real one, or answers nil when there is none. A tap
    /// the game took when it had to refuse it, and a pick that no capture holds, are answered with a line that
    /// starts "BUG: ".
    func simAutoplay() -> String? {
        guard phase == .playPhase else {
            // Not this player's play: someone else's, an animation still running, or the game over. The hand and
            // the table can be tapped all the same, and for a moment so can a Play button on its way out.
            if let card = SimRandom.pick(displayedHand), let bug = simRefused("\(name(card)) out of turn", { tapHand(card) }) { return bug }
            if let card = SimRandom.pick(displayTable.tableCards), let bug = simRefused("\(name(card)) on the table out of turn", { tapTable(card) }) { return bug }
            return simRefused("Play out of turn", { confirmPlay() })
        }
        if let owed = owedRoundResult {
            roundResultsWereRead(round: owed.round)
            return "closed the last round's results"
        }

        let table = displayTable.tableCards
        guard let raised = selectedHandCard else {
            if SimRandom.chance(1, in: 10) {
                if let stray = SimRandom.pick(table), let bug = simRefused("\(name(stray)) on the table with no card raised", { tapTable(stray) }) { return bug }
                if let bug = simRefused("Play with no card raised", { confirmPlay() }) { return bug }
            }
            guard let card = SimRandom.pick(displayedHand) else { return nil }
            tapHand(card)
            return "raised \(name(card))"
        }

        let options = legalOptionsForSelection
        guard simPickFitsACapture else {
            return "BUG: the table cards picked with \(name(raised)) are part of no capture it can make (\(selectedTableCards.map(name).joined(separator: ", ")))"
        }
        if SimRandom.chance(1, in: 8) {
            if let wrong = SimRandom.pick(table.filter { card in !options.contains { $0.contains(card) } }),
               let bug = simRefused("\(name(wrong)), which no capture with \(name(raised)) includes", { tapTable(wrong) }) { return bug }
            if !isSelectionPlayable, let bug = simRefused("Play before the capture is complete", { confirmPlay() }) { return bug }
        }

        if SimRandom.chance(1, in: 12) {
            tapHand(raised)
            return "put \(name(raised)) back"
        }
        if let other = SimRandom.pick(displayedHand.filter { $0 != raised }), SimRandom.chance(1, in: 8) {
            tapHand(other)
            return "raised \(name(other)) instead"
        }

        // A card of another capture than the one being picked: the pick changes over to it.
        let highlighted = highlightedTableCards
        let elsewhere = table.filter { card in
            !selectedTableCards.contains(card) && !highlighted.contains(card.id) && options.contains { $0.contains(card) }
        }
        if let other = SimRandom.pick(elsewhere), SimRandom.chance(1, in: isSelectionPlayable ? 3 : 6) {
            tapTable(other)
            guard selectedTableCards.contains(other), simPickFitsACapture else {
                return "BUG: \(name(other)) is part of a capture with \(name(raised)) and the pick did not change over to it"
            }
            return "changed the capture over to \(name(other))"
        }

        if isSelectionPlayable {
            if let picked = SimRandom.pick(selectedTableCards), SimRandom.chance(1, in: 10) {
                tapTable(picked)
                return "took \(name(picked)) back out of the capture"
            }
            let captures = selectedTableCards
            confirmPlay()
            // Play tapped again before its button has gone, then the hand and the table while the card is still
            // on its way. At two seats the round's last card leaves the turn with the same player, so the table
            // itself would take another card: only the handlers' own guards stop it.
            if SimRandom.chance(1, in: 4) {
                if let bug = simRefused("Play a second time", { confirmPlay() }) { return bug }
                if let card = SimRandom.pick(displayedHand), let bug = simRefused("\(name(card)) while the last play is still animating", { tapHand(card) }) { return bug }
                if let card = SimRandom.pick(displayTable.tableCards), let bug = simRefused("\(name(card)) on the table while the last play is still animating", { tapTable(card) }) { return bug }
            }
            return captures.isEmpty ? "played \(name(raised)) to the table" : "played \(name(raised)) and took \(captures.map(name).joined(separator: ", "))"
        }

        if let next = SimRandom.pick(table.filter { highlighted.contains($0.id) }) {
            tapTable(next)
            return "picked \(name(next)) to take"
        }
        cancelSelection()
        return "put \(name(raised)) back"
    }

    /// Everything a tap can change: the table, what is on screen and still waiting to be shown, the turn and its
    /// decisions so far, and the cards picked.
    private struct SimState: Equatable {
        let table: ScopaTable
        let shown: ScopaTable
        let turn: Int
        let decisions: Int
        let waiting: Int
        let raised: Card?
        let picked: [Card]
    }

    private var simState: SimState {
        SimState(table: table, shown: displayTable, turn: simTurnNumber, decisions: simMidTurnDecisionCount, waiting: simPendingStepCount,
                 raised: selectedHandCard, picked: selectedTableCards)
    }

    /// Makes a tap the game has to refuse. Nil if the game is as it was; otherwise what it took, as a "BUG: " line.
    private func simRefused(_ tap: String, _ make: () -> Void) -> String? {
        let before = simState
        make()
        return simState == before ? nil : "BUG: the game took a tap it had to refuse (\(tap))"
    }

    /// The table cards picked so far are all part of one capture the raised card can make.
    private var simPickFitsACapture: Bool {
        legalOptionsForSelection.contains { option in selectedTableCards.allSatisfy(option.contains) }
    }

    private func name(_ card: Card) -> String { "\(card.rank) of \(card.suit)" }

    var simResult: String { "winner=\(table.winningTeam.map(String.init) ?? "-") scores=\(table.scores)" }

    var simSummary: String {
        "scopa turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) round=\(table.roundNumber) actor=\(table.actor.map(String.init) ?? "-") scores=\(table.scores) raised=\(selectedHandCard.map(name) ?? "-") picked=\(selectedTableCards.count) pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase) headToHead=\(is1v1)"
    }
}
#endif
