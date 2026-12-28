//
//  EuchreTableSim.swift
//  DeckedOut
//
//  Lets the table testers play a Euchre table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Euchre knows.
//

#if DEBUG
import Foundation

extension EuchreManager: TableSimPlayable {
    /// One tap, as the bid bar, the discard bar and the hand view make them: the "Go alone" toggle on or off, a pass,
    /// a call, picking a discard (or another, or none), confirming it, playing a card.
    ///
    /// Now and then it first makes a tap the game has to refuse, through the same functions: a card the trick doesn't
    /// allow, a card tapped while the bid bar is up or while the table waits on someone else, Discard with nothing
    /// picked, the same button a second time, a second card while the first is on its way. A refused tap is not an
    /// action, so the call goes on to a real one. If the game takes one, the answer is a line starting "BUG:", which
    /// fails the game in the table harness.
    func simAutoplay() -> String? {
        switch phase {
        case .biddingPhase:
            // The hand is on screen under the bid bar, and its cards take taps: none may be played before trump is named.
            if SimRandom.chance(1, in: 8), let card = SimRandom.pick(displayedPlayerHand),
               let bug = simBug(ifTaken: "a card tapped during the bidding (\(card.rank) of \(card.suit))", { play(card) }) { return bug }
            // The toggle is a tap of its own, on or back off, before the call or the pass it may ride with.
            if SimRandom.chance(1, in: 5) {
                toggleAlone()
                return "switched go alone \(pendingAlone ? "on" : "off")"
            }
            let calls = displayTable.legalCalls(forSeat: viewerSeat)
            let turn = turnNumber
            guard SimRandom.chance(2, in: 5), let suit = SimRandom.pick(calls) else {
                pass()
                return simBug(ifTaken: "a second tap on Pass", { pass() }) ?? simBugIfUnsaid(since: turn) ?? "passed"
            }
            let alone = pendingAlone
            call(suit)
            return simBug(ifTaken: "a second tap on the call button", { call(suit) }) ?? simBugIfUnsaid(since: turn)
                ?? "called \(suit)\(alone ? " alone" : "")"
        case .discardPhase:
            // The view keeps Discard disabled until a card is raised; the manager refuses it on its own account too.
            if pendingDiscard == nil, SimRandom.chance(1, in: 3),
               let bug = simBug(ifTaken: "Discard with no card picked", { confirmDiscard() }) { return bug }
            // Pick a card (or pick another, or take the pick back), then confirm.
            if let picked = pendingDiscard, SimRandom.chance(3, in: 4) {
                let turn = turnNumber
                confirmDiscard()
                return simBug(ifTaken: "a second tap on Discard", { confirmDiscard() }) ?? simBugIfUnsaid(since: turn)
                    ?? "discarded \(picked.rank) of \(picked.suit)"
            }
            guard let card = SimRandom.pick(displayedPlayerHand) else { return nil }
            selectDiscard(card)
            return pendingDiscard == nil ? "took back the discard pick" : "picked \(card.rank) of \(card.suit) to discard"
        case .playPhase:
            let hand = displayedPlayerHand
            // The dimmed cards take taps too. One of them must change nothing at the table and say why, on the
            // status line and to VoiceOver.
            var refusal = ""
            if let unplayable = SimRandom.pick(hand.filter { !playableCardIDs.contains($0.id) }), SimRandom.chance(1, in: 8) {
                let refusals = refusedPlayCount
                if let bug = simBug(ifTaken: "\(unplayable.rank) of \(unplayable.suit), which the trick doesn't allow", saysWhy: true, { play(unplayable) }) { return bug }
                guard phase == .playPhase, refusedPlayCount == refusals + 1, showsFollowSuitHint, statusNote == Self.followSuitHint,
                      Self.simSpoken.last == Self.followSuitHint else {
                    return "BUG: Euchre refused \(unplayable.rank) of \(unplayable.suit) without saying why | \(simSummary)"
                }
                refusal = "tapped \(unplayable.rank) of \(unplayable.suit), which can't be played (refused, hint up"
                if SimRandom.chance(1, in: 2) {
                    clearFollowSuitHint() //what the view does once the hint has been up a moment
                    guard !showsFollowSuitHint, statusNote == Self.yourTurnText else {
                        return "BUG: Euchre's follow-suit hint didn't come down | \(simSummary)"
                    }
                    refusal += ", then down"
                }
                refusal += "); then "
            }
            guard let card = SimRandom.pick(hand.filter { playableCardIDs.contains($0.id) }) else { return nil }
            let turn = turnNumber
            play(card)
            if showsFollowSuitHint { return "BUG: Euchre left the follow-suit hint up over a card that was played | \(simSummary)" }
            // The card is on its way and the rest of the hand is still under the player's thumb. Whoever takes the
            // trick leads the next one, so the engine alone would take a second card from them here.
            let second = SimRandom.pick(displayedPlayerHand) ?? card
            return simBug(ifTaken: "a second card (\(second.rank) of \(second.suit)) while the first was on its way", { play(second) })
                ?? simBugIfUnsaid(since: turn) ?? "\(refusal)played \(card.rank) of \(card.suit)"
        default:
            // Nothing to tap that does anything. The player's cards are on screen all the same, whoever the table is
            // waiting on and after the game has ended: a tap on one must play nothing.
            if mySeat != nil, SimRandom.chance(1, in: 2), let card = SimRandom.pick(displayedPlayerHand),
               let bug = simBug(ifTaken: "a card tapped out of turn (\(card.rank) of \(card.suit), \(phase))", { play(card) }) { return bug }
            // Whoever opens the table while it waits on somebody else, someone with no seat included, is told who that is.
            if phase == .idlePhase, mySeat != nil || isWatching, lobbyIsFull, !isJoiningPhase, !requiresUpdate, !loadFailed,
               !displayTable.isOver, let actor = displayTable.actor, actor != mySeat, statusNote?.isEmpty != false {
                return "BUG: Euchre's table doesn't say who it is waiting for | \(simSummary)"
            }
            return nil
        }
    }

    /// Makes a tap the game must refuse. Nil if nothing moved: not the table, not what is shown or waiting to be,
    /// not the turn, not what is picked. Otherwise the line that fails the game. Only a card the trick doesn't allow
    /// (`saysWhy`) may put the follow-suit hint up: anywhere else it would be telling the player something untrue.
    private func simBug(ifTaken what: String, saysWhy: Bool = false, _ tap: () -> Void) -> String? {
        let before = (table: table, shown: displayTable, decisions: turnDecisions, waiting: pendingSteps, turn: turnNumber,
                      alone: pendingAlone, discard: pendingDiscard, hint: showsFollowSuitHint, refusals: refusedPlayCount)
        tap()
        let refused = table == before.table && displayTable == before.shown && turnDecisions == before.decisions
            && pendingSteps == before.waiting && turnNumber == before.turn && pendingAlone == before.alone && pendingDiscard == before.discard
        guard refused else { return "BUG: Euchre took \(what) | \(simSummary)" }
        guard saysWhy || (showsFollowSuitHint == before.hint && refusedPlayCount == before.refusals) else {
            return "BUG: Euchre answered \(what) with the follow-suit hint | \(simSummary)"
        }
        return nil
    }

    /// A turn that was sent has something to say for itself: the whole conversation is notified with it.
    private func simBugIfUnsaid(since turn: Int) -> String? {
        guard turnNumber != turn, lastMoveSummary?.isEmpty != false else { return nil }
        return "BUG: Euchre sent turn \(turnNumber) with no summary of the move | \(simSummary)"
    }

    var simResult: String { "winner=team \(table.winningTeam.map(String.init) ?? "-") scores=\(table.scores)" }

    var simSummary: String {
        "euchre turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) hand=\(table.handNumber) dealer=\(table.dealer) trick=\(table.trickNumber) actor=\(table.actor.map(String.init) ?? "-") trump=\(table.trump.map { "\($0)" } ?? "-") scores=\(table.scores) pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase) alone=\(pendingAlone) discard=\(pendingDiscard.map { "\($0.rank) of \($0.suit)" } ?? "-")"
    }
}

extension EuchreManager {
    /// The last few things handed to VoiceOver, newest last, whether or not it is running: `postAnnouncement` notes
    /// each one here in debug builds. No tester has VoiceOver's ear, and a refusal that isn't said aloud, or a move
    /// played back in the wrong words, shows nowhere else.
    private(set) static var simSpoken: [String] = []

    static func simHeard(_ text: String) {
        simSpoken = Array((simSpoken + [text]).suffix(40))
    }

    static func simForgetSpoken() {
        simSpoken = []
    }
}
#endif
