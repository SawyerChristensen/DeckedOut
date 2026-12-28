//
//  HeartsTableSim.swift
//  DeckedOut
//
//  Lets the table testers play a Hearts table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Hearts knows.
//

#if DEBUG
import Foundation

extension HeartsManager: TableSimPlayable {
    /// One thing a player could do, through the handlers the hand view and the pass bar call: picking a card for
    /// the pass, taking one back, confirming, playing a card. Now and then a tap the game has to refuse comes
    /// first (Pass before three cards are picked, a fourth card, a card that can't be played) or straight after
    /// (Pass twice, the hand again while the tap is still animating), and whenever the decision isn't this
    /// player's, a card and Pass are tapped anyway. A refused tap is not an action: the call goes on to a real
    /// one, or answers nil when there is none. A tap the game took when it had to refuse it is answered with a
    /// line that starts "BUG: ".
    func simAutoplay() -> String? {
        switch phase {
        case .passingPhase:
            let unpicked = displayedPlayerHand.filter { card in !pendingPass.contains { $0.id == card.id } }
            if SimRandom.chance(1, in: 8) {
                if pendingPass.count < 3 {
                    if let bug = simRefused("Pass with \(pendingPass.count) of 3 picked", { confirmPass() }) { return bug }
                } else if let fourth = SimRandom.pick(unpicked) {
                    if let bug = simRefused("a fourth card for the pass, \(fourth.rank) of \(fourth.suit)", { togglePassCard(fourth) }) { return bug }
                }
            }
            if let picked = SimRandom.pick(pendingPass), SimRandom.chance(1, in: 8) {
                togglePassCard(picked)
                return "took \(picked.rank) of \(picked.suit) back from the pass"
            }
            if pendingPass.count < 3 {
                guard let card = SimRandom.pick(unpicked) else { return nil }
                togglePassCard(card)
                return "picked \(card.rank) of \(card.suit) to pass"
            }
            confirmPass()
            // Pass tapped again before its bar has gone, then the hand: there is nothing to send a second time.
            if SimRandom.chance(1, in: 4) {
                if let bug = simRefused("Pass a second time", { confirmPass() }) { return bug }
                if let bug = simTapsHandWhileAnimating() { return bug }
            }
            return "confirmed the pass"
        case .playPhase:
            let hand = displayedPlayerHand
            if SimRandom.chance(1, in: 8), let unplayable = SimRandom.pick(hand.filter { !playableCardIDs.contains($0.id) }) {
                let tap = "\(unplayable.rank) of \(unplayable.suit), which can't be played"
                clearRefusedPlay()
                if let bug = simRefused(tap, { play(unplayable) }) { return bug }
                if refusedPlay == nil { return "BUG: the game refused a card without saying why (\(tap))" }
            }
            guard let card = SimRandom.pick(hand.filter { playableCardIDs.contains($0.id) }) else { return nil }
            play(card)
            // The hand tapped again while the card is on its way to the trick. A trick's winner leads the next one in
            // the same turn, so the table itself would take a second card: only the handler's own guard stops it.
            if SimRandom.chance(1, in: 4), let bug = simTapsHandWhileAnimating() { return bug }
            return "played \(card.rank) of \(card.suit)"
        default:
            // Not this player's decision: someone else's, an animation still running, or the game over. The hand
            // can be tapped all the same, and for a moment so can a pass bar on its way out.
            if let card = SimRandom.pick(displayedPlayerHand), let bug = simRefused("\(card.rank) of \(card.suit) out of turn", { play(card) }) { return bug }
            return simRefused("Pass out of turn", { confirmPass() })
        }
    }

    /// Everything a tap can change: the table, what is on screen and still waiting to be shown, the turn and its
    /// decisions so far, and the cards picked for the pass.
    private struct SimState: Equatable {
        let table: HeartsTable
        let shown: HeartsTable
        let turn: Int
        let decisions: Int
        let waiting: Int
        let picked: [Int]
    }

    private var simState: SimState {
        SimState(table: table, shown: displayTable, turn: simTurnNumber, decisions: simMidTurnDecisionCount, waiting: simPendingStepCount, picked: pendingPass.map(\.id))
    }

    /// A card of the hand as it is still shown, tapped while the last tap's steps are waiting to be animated.
    private func simTapsHandWhileAnimating() -> String? {
        guard simPendingStepCount > 0, let card = SimRandom.pick(displayedPlayerHand) else { return nil }
        return simRefused("\(card.rank) of \(card.suit) while the last tap is still animating", { play(card) })
    }

    /// Makes a tap the game has to refuse. Nil if the game is as it was; otherwise what it took, as a "BUG: " line.
    private func simRefused(_ tap: String, _ make: () -> Void) -> String? {
        let before = simState
        make()
        return simState == before ? nil : "BUG: the game took a tap it had to refuse (\(tap))"
    }

    var simResult: String { "winner=\(table.winningSeat.map(String.init) ?? "-") scores=\(table.scores)" }

    var simSummary: String {
        "hearts turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) hand=\(table.handNumber) trick=\(table.trickNumber) actor=\(table.actor.map(String.init) ?? "-") scores=\(table.scores) picked=\(pendingPass.count) pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase)"
    }
}
#endif
