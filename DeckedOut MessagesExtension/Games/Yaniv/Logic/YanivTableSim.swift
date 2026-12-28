//
//  YanivTableSim.swift
//  DeckedOut
//
//  Lets the table testers play a Yaniv table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Yaniv knows.
//

#if DEBUG
import Foundation

extension YanivManager: TableSimPlayable {
    /// One tap at a time, as a player makes them: call Yaniv when it is allowed (usually), or raise a discard card
    /// by card in any order (a set or a run when the hand has one, mostly its costliest), tap the deck or an end of
    /// the pile to draw from, and play. Now and then it does what a player who isn't sure does: lowers a card again,
    /// raises one that goes nowhere, takes the draw back or moves it to another card, changes the discard after
    /// choosing the draw, or closes a results panel it was still owed.
    ///
    /// Now and then it first makes a tap the game has to refuse, through the same functions: a hand card, the deck,
    /// an end of the pile, Play or Yaniv! while the table waits on someone else, is still showing a move or is over;
    /// the deck or the pile before the raised cards make a discard; Play with no draw chosen; Yaniv! with a hand too
    /// high to call; the same button a second time. A refused tap is not an action, so the call goes on to a real
    /// one. If the game takes one, the answer is a line starting "BUG:", which fails the game in the table harness.
    func simAutoplay() -> String? {
        guard phase == .playPhase else {
            // Nothing to tap that does anything. The cards, the deck and the pile are on screen all the same, whoever
            // the table is waiting on, while a move is shown and after the game has ended: a tap must change nothing.
            if SimRandom.chance(1, in: 3), let bug = simBugOnIdleTap() { return bug }
            return nil
        }

        // A round's results this device still owes: the view shows them before anything else, and a tap closes
        // them. Sometimes the player plays on underneath instead, and they stay owed.
        if let owed = roundResultToShow, SimRandom.chance(3, in: 4) {
            roundResultWasShown(owed)
            return "closed the results of the last round"
        }

        let offered = [YanivDrawSource.stock, .pickupFirst, .pickupLast].filter { $0 == .stock || Self.pickupCard(for: $0, in: displayTable) != nil }

        // Taps the game has to refuse, before the one it takes. The view keeps both buttons disabled for these; the
        // manager refuses them on its own account too.
        if pendingSource == nil, SimRandom.chance(1, in: 16),
           let bug = simBug(ifTaken: "Play with no draw chosen", { confirmDiscard() }) { return bug }
        if !canCallYanivForViewer, SimRandom.chance(1, in: 16),
           let bug = simBug(ifTaken: "Yaniv! with a hand of \(myHandValue)", { callYaniv() }) { return bug }
        // The deck and the ends of the pile take taps all turn long; before the raised cards make a discard, none chooses a draw.
        if selectionState != .combo, SimRandom.chance(1, in: 12), let source = SimRandom.pick(offered),
           let bug = simBug(ifTaken: "a draw from \(source) before the raised cards made a discard", { chooseDrawSource(source) }) { return bug }

        if selectedCardIDs.isEmpty, pendingSource == nil, canCallYanivForViewer, SimRandom.chance(5, in: 6) {
            let total = myHandValue, turn = turnNumber, made = turnDecisions.count
            callYaniv()
            guard turnNumber != turn || turnDecisions.count == made + 1 else { return "BUG: Yaniv refused a call it offered | \(simSummary)" }
            // The round's results are on their way and the buttons and cards are still under the player's thumb. A
            // caller who won begins the next round with a new hand, so the engine alone would take a second call
            // from one that is low enough, or a card of the hand that is about to be replaced.
            let stray = SimRandom.pick(displayedHand)
            return simBug(ifTaken: "a second tap on Yaniv!", { callYaniv() })
                ?? stray.flatMap { card in simBug(ifTaken: "a card tapped while the call was being shown", { toggleSelection(card) }) }
                ?? simBugIfUnsaid(since: turn) ?? "called Yaniv with \(total)"
        }

        let hand = displayedHand
        let selected = selectedCards
        let unraised = hand.filter { !selectedCardIDs.contains($0.id) }

        if let source = pendingSource {
            // Second thoughts with the draw already chosen. Changing the raised cards drops the draw whenever what
            // is left is no longer a discard.
            switch SimRandom.below(20) {
            case 0:
                if let card = SimRandom.pick(selected) {
                    toggleSelection(card)
                    return "lowered a card after choosing the draw"
                }
            case 1:
                if let card = SimRandom.pick(unraised) {
                    toggleSelection(card)
                    return "raised another card after choosing the draw"
                }
            case 2:
                chooseDrawSource(source)
                return "took the draw back"
            case 3:
                if let other = SimRandom.pick(offered.filter({ $0 != source })) {
                    chooseDrawSource(other)
                    return "moved the draw from \(source) to \(other)"
                }
            default:
                break
            }
            let count = selectedCardIDs.count, turn = turnNumber
            confirmDiscard()
            guard turnNumber != turn else { return "BUG: Yaniv didn't send a discard it offered | \(simSummary)" }
            // The cards are on their way and Play is still under the player's thumb.
            return simBug(ifTaken: "a second tap on Play", { confirmDiscard() }) ?? simBugIfUnsaid(since: turn)
                ?? "discarded \(count) card(s), drawing from \(source)"
        }

        // A stray tap: any other card, whether or not it can join the raised ones.
        if !selectedCardIDs.isEmpty, SimRandom.chance(1, in: 16), let stray = SimRandom.pick(unraised) {
            toggleSelection(stray)
            return "raised a stray card"
        }
        let joinable = unraised.filter { Self.canComplete(selected + [$0], from: hand) }

        switch selectionState {
        case .nothing:
            // The first card of the hand's costliest discard, mostly; else any card.
            let best = Self.costliestCombo(in: hand)
            guard let card = (SimRandom.chance(4, in: 5) ? SimRandom.pick(best) : nil) ?? SimRandom.pick(hand) else { return nil }
            toggleSelection(card)
            return "picked a card to discard"
        case .unfinishedRun:
            guard let more = SimRandom.pick(joinable) else { return nil }
            toggleSelection(more)
            return "added a card to the run"
        case .noCombo:
            // The only way back there is on the table: tap a raised card down again.
            guard let card = SimRandom.pick(selected) else { return nil }
            toggleSelection(card)
            return "lowered a card that made no combo"
        case .combo:
            // Grow the discard if more of the hand can join it, mostly; now and then think again and lower a card;
            // otherwise choose where to draw from.
            if let more = SimRandom.pick(joinable), SimRandom.chance(3, in: 4) {
                toggleSelection(more)
                return "added a card to the discard"
            }
            if SimRandom.chance(1, in: 16), let card = SimRandom.pick(selected) {
                toggleSelection(card)
                return "lowered a card"
            }
            let pickups = offered.filter { $0 != .stock }
            let cheap = pickups.filter { (Self.pickupCard(for: $0, in: displayTable)?.pointValue ?? 10) <= 2 }
            let source: YanivDrawSource
            if let low = SimRandom.pick(cheap), SimRandom.chance(3, in: 4) {
                source = low
            } else if SimRandom.chance(1, in: 5), let any = SimRandom.pick(pickups) {
                source = any
            } else {
                source = .stock
            }
            chooseDrawSource(source)
            return "chose to draw from \(source)"
        }
    }

    /// A tap on whatever is under the player's thumb while the game has nothing for them to do.
    private func simBugOnIdleTap() -> String? {
        switch SimRandom.below(5) {
        case 0:
            guard let card = SimRandom.pick(displayedHand) else { return nil }
            return simBug(ifTaken: "a hand card tapped out of turn (\(phase))", { toggleSelection(card) })
        case 1:
            return simBug(ifTaken: "the deck tapped out of turn (\(phase))", { chooseDrawSource(.stock) })
        case 2:
            return simBug(ifTaken: "a discarded card tapped out of turn (\(phase))", { chooseDrawSource(.pickupFirst) })
        case 3:
            return simBug(ifTaken: "Play out of turn (\(phase))", { confirmDiscard() })
        default:
            return simBug(ifTaken: "Yaniv! out of turn (\(phase))", { callYaniv() })
        }
    }

    /// Makes a tap the game must refuse. Nil if nothing moved: not the table, not what is shown or waiting to be,
    /// not the turn, not what is raised or chosen, not the results still owed. Otherwise the line that fails the game.
    private func simBug(ifTaken what: String, _ tap: () -> Void) -> String? {
        let before = (table: table, shown: displayTable, decisions: turnDecisions, waiting: pendingSteps, turn: turnNumber,
                      raised: selectedCardIDs, draw: pendingSource, owed: unshownRound)
        tap()
        let refused = table == before.table && displayTable == before.shown && turnDecisions == before.decisions
            && pendingSteps == before.waiting && turnNumber == before.turn && selectedCardIDs == before.raised
            && pendingSource == before.draw && unshownRound == before.owed
        return refused ? nil : "BUG: Yaniv took \(what) | \(simSummary)"
    }

    /// A turn that was sent has something to say for itself: the whole conversation is notified with it.
    private func simBugIfUnsaid(since turn: Int) -> String? {
        guard turnNumber != turn, lastMoveSummary?.isEmpty != false else { return nil }
        return "BUG: Yaniv sent turn \(turnNumber) with no summary of the move | \(simSummary)"
    }

    /// The discard that sheds the most points: what a player trying to get low would lay down.
    private static func costliestCombo(in hand: [YanivCard]) -> [YanivCard] {
        var best: [YanivCard] = []
        var bestValue = -1
        for mask in 1..<(1 << min(hand.count, 5)) {
            let cards = hand.prefix(5).enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element)
            let value = cards.reduce(0) { $0 + $1.pointValue }
            if value > bestValue, YanivTable.isValidCombo(cards) {
                best = cards
                bestValue = value
            }
        }
        return best
    }

    var simResult: String { "winner=\(table.winningSeat.map(String.init) ?? "-") scores=\(table.scores) active=\(table.activeSeats)" }

    var simSummary: String {
        "yaniv turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) round=\(table.roundNumber) actor=\(table.actor.map(String.init) ?? "-") scores=\(table.scores) pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase) headToHead=\(is1v1)"
    }
}

extension YanivManager {
    /// The last few things handed to VoiceOver, newest last, whether or not it is running: `postAnnouncement` notes
    /// each one here in debug builds. No tester has VoiceOver's ear, and a move played back in the wrong words, or
    /// said twice, shows nowhere else.
    private(set) static var simSpoken: [String] = []

    static func simHeard(_ text: String) {
        simSpoken = Array((simSpoken + [text]).suffix(40))
    }

    static func simForgetSpoken() {
        simSpoken = []
    }
}
#endif
