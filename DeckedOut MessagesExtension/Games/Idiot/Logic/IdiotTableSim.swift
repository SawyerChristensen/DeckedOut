//
//  IdiotTableSim.swift
//  DeckedOut
//
//  Lets the table testers play an Idiot table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Idiot knows.
//

#if DEBUG
import Foundation

extension IdiotManager {
    /// `IDIOT_VARIANT=vandtia` (or `idiot`) in the environment deals every new table by that rule set, whatever
    /// the machine's region, so the testers can play both.
    static var simForcedVariant: IdiotVariant? {
        ProcessInfo.processInfo.environment["IDIOT_VARIANT"].flatMap(IdiotVariant.init(rawValue:))
    }
}

extension IdiotManager: TableSimPlayable {
    /// One tap, as the hand, the table cards and the mode bar make them. Swap turn: a card from either row, its
    /// partner from the other, a pick put back or moved, then Ready. Play turn: raising a card, adding one of its
    /// rank, lowering one, changing rank, Play or a second tap on a lone card, a blind card, the forced pick-up, and
    /// Vändtia's pick-up by choice with its second tap.
    ///
    /// Now and then it first makes a tap the game has to refuse: a card the pile doesn't take, a card of a row that
    /// isn't in play yet, Play with nothing raised, a second tap on what has just done its work, any card while the
    /// table waits on someone else. A refused tap is no action, so the same call goes on to a real one. If the game
    /// took it the answer starts "BUG: ", which fails the game in the table harness.
    func simAutoplay() -> String? {
        switch phase {
        case .swapPhase: return simSwapTap()
        case .playPhase: return simPlayTap()
        default:         return simTapOutOfTurn()
        }
    }

    private func simSwapTap() -> String? {
        var refused = ""
        // The face-down cards lie under the face-up row and take taps: none may be played before play begins.
        if SimRandom.chance(1, in: 10) {
            let slot = SimRandom.below(3)
            if let bug = simBug(ifTaken: "face-down card \(slot) tapped while swapping", { playBlind(index: slot) }) { return bug }
            refused = "tapped a face-down card while swapping (refused); then "
        }
        let hand = displayedPlayerHand
        let faceUp = displayedPlayerFaceUp
        if let pick = swapPick {
            let sameRow = pick.zone == .hand ? hand : faceUp
            let otherRow = pick.zone == .hand ? faceUp : hand
            if SimRandom.chance(1, in: 8) {
                tap(pick.card, zone: pick.zone)
                return refused + "put the picked card back"
            }
            if let other = SimRandom.pick(sameRow.filter { $0 != pick.card }), SimRandom.chance(1, in: 6) {
                tap(other, zone: pick.zone)
                return refused + "picked another card of the same row instead"
            }
            guard let partner = SimRandom.pick(otherRow) else { return nil }
            tap(partner, zone: pick.zone == .hand ? .faceUp : .hand)
            return refused + "swapped \(pick.card.rank) of \(pick.card.suit) with \(partner.rank) of \(partner.suit)"
        }
        if SimRandom.chance(1, in: 3) {
            let exchanged = swapArrangement != nil
            let turn = turnNumber
            ready()
            // Ready is still under the thumb, and whoever declares last may be the one to lead.
            return simBug(ifTaken: "a second tap on Ready", { ready() }) ?? simBugIfUnsaid(since: turn)
                ?? refused + (exchanged ? "tapped Ready after swapping" : "tapped Ready with the cards as dealt")
        }
        let fromHand = SimRandom.chance(1, in: 2)
        guard let card = SimRandom.pick(fromHand ? hand : faceUp) else { return nil }
        tap(card, zone: fromHand ? .hand : .faceUp)
        return refused + "picked \(card.rank) of \(card.suit) from \(fromHand ? "the hand" : "the face-up row") to swap"
    }

    private func simPlayTap() -> String? {
        if canPlayBlind {
            let slots = displayTable.faceDown[viewerSeat].indices.filter { displayTable.faceDown[viewerSeat][$0] != nil }
            guard let slot = SimRandom.pick(slots) else { return nil }
            let turn = turnNumber
            playBlind(index: slot)
            return simBug(ifTaken: "a second tap on face-down card \(slot) while it was turning over", { playBlind(index: slot) })
                ?? simBugIfUnsaid(since: turn) ?? "played face-down card \(slot) blind"
        }
        guard let zone = viewerZone else { return nil }
        let cards = zone == .hand ? displayedPlayerHand : displayedPlayerFaceUp
        let legal = cards.filter { legalCardIDs.contains($0.id) }

        var refused = ""
        if SimRandom.chance(1, in: 6) {
            switch SimRandom.below(4) {
            case 0: // a card the pile doesn't take: dimmed, and still a card under the finger
                guard let card = SimRandom.pick(cards.filter { !legalCardIDs.contains($0.id) }) else { break }
                if let bug = simBug(ifTaken: "\(card.rank) of \(card.suit), which the pile refuses", { tap(card, zone: zone) }) { return bug }
                refused = "tapped \(card.rank) of \(card.suit), which the pile refuses; then "
            case 1: // a face-up card while there is still a hand to play first
                guard zone == .hand, let card = SimRandom.pick(displayedPlayerFaceUp) else { break }
                if let bug = simBug(ifTaken: "a face-up card (\(card.rank) of \(card.suit)) while still holding a hand", { tap(card, zone: .faceUp) }) { return bug }
                refused = "tapped a face-up card while still holding a hand (refused); then "
            case 2: // a face-down card while there are cards to play before it
                let slot = SimRandom.below(3)
                if let bug = simBug(ifTaken: "face-down card \(slot) with cards still to play before it", { playBlind(index: slot) }) { return bug }
                refused = "tapped a face-down card too early (refused); then "
            default: // the bar shows Play only once a card is up; the manager refuses it on its own account too
                guard selectedCards.isEmpty else { break }
                if let bug = simBug(ifTaken: "Play with nothing raised", { confirmSelection() }) { return bug }
                refused = "tapped Play with nothing raised (refused); then "
            }
        }

        if mustPickUp {
            let turn = turnNumber
            pickUp()
            return simBug(ifTaken: "a second tap on Pick up the pile", { pickUp() }) ?? simBugIfUnsaid(since: turn)
                ?? refused + "picked up the pile (nothing to play)"
        }
        if isPickUpArmed {
            if SimRandom.chance(3, in: 4) {
                let turn = turnNumber
                pickUp()
                return simBug(ifTaken: "a third tap on Pick up", { pickUp() }) ?? simBugIfUnsaid(since: turn)
                    ?? refused + "confirmed picking up the pile by choice"
            }
            guard let card = SimRandom.pick(legal) else { return nil }
            tap(card, zone: zone)
            return refused + "raised a card instead of picking up"
        }

        guard let raised = selectedCards.first else {
            if canPickUp, SimRandom.chance(1, in: 10) {
                // The first of two taps takes nothing: it arms the button and says what the second would cost.
                let before = (table: table, decisions: simMidTurnDecisionCount, turn: turnNumber)
                pickUp()
                guard isPickUpArmed, table == before.table, simMidTurnDecisionCount == before.decisions, turnNumber == before.turn,
                      Self.simSpoken.last == pickUpArmedAnnouncement else {
                    return "BUG: Idiot's first tap on Pick up did more than arm the button and say so"
                }
                return refused + "tapped Pick up (first of two taps)"
            }
            // Mostly as a person plays: the lowest card the pile takes, keeping the 2s and 10s for last.
            let plain = legal.filter { !IdiotTable.isSpecial($0.rank) }
            let lowest = (plain.isEmpty ? legal : plain).min { idiotStrength($0.rank) < idiotStrength($1.rank) }
            guard let card = SimRandom.chance(3, in: 4) ? lowest : SimRandom.pick(legal) else { return nil }
            tap(card, zone: zone)
            return refused + "raised \(card.rank) of \(card.suit)"
        }

        let sameRank = legal.filter { $0.rank == raised.rank && !selectedCards.contains($0) }
        if let more = SimRandom.pick(sameRank), SimRandom.chance(1, in: 2) {
            tap(more, zone: zone)
            return refused + "added \(more.rank) of \(more.suit) to the raise"
        }
        if selectedCards.count > 1, let lowered = SimRandom.pick(selectedCards), SimRandom.chance(1, in: 6) {
            tap(lowered, zone: zone)
            return refused + "lowered \(lowered.rank) of \(lowered.suit)"
        }
        if let other = SimRandom.pick(legal.filter { $0.rank != raised.rank }), SimRandom.chance(1, in: 8) {
            tap(other, zone: zone)
            return refused + "raised \(other.rank) of \(other.suit) instead"
        }
        let count = selectedCards.count
        let turn = turnNumber
        if count == 1, SimRandom.chance(1, in: 2) {
            tap(raised, zone: zone)
            // The card is on its way and the rest of the row is still under the thumb. A burn gives the same seat
            // the next play, so the engine alone would take a second card from them here.
            let second = SimRandom.pick(zone == .hand ? displayedPlayerHand : displayedPlayerFaceUp) ?? raised
            return simBug(ifTaken: "a second card (\(second.rank) of \(second.suit)) while the first was on its way", { tap(second, zone: zone) })
                ?? simBugIfUnsaid(since: turn) ?? refused + "played \(raised.rank) of \(raised.suit) with a second tap"
        }
        confirmSelection()
        return simBug(ifTaken: "a second tap on Play", { confirmSelection() }) ?? simBugIfUnsaid(since: turn)
            ?? refused + "played \(count) card(s) of rank \(raised.rank)"
    }

    /// The table isn't waiting on this player: it is someone else's turn, a seat is still open, the game is over, or
    /// they have no seat at all. Their cards are on screen all the same and take taps. None may do anything, so
    /// there is never an action to report from here.
    private func simTapOutOfTurn() -> String? {
        guard SimRandom.chance(1, in: 2) else { return nil }
        if let card = SimRandom.pick(displayedPlayerHand),
           let bug = simBug(ifTaken: "a hand card tapped out of turn (\(card.rank) of \(card.suit), \(phase))", { tap(card, zone: .hand) }) { return bug }
        if let card = SimRandom.pick(displayedPlayerFaceUp),
           let bug = simBug(ifTaken: "a face-up card tapped out of turn (\(card.rank) of \(card.suit), \(phase))", { tap(card, zone: .faceUp) }) { return bug }
        let slot = SimRandom.below(3)
        return simBug(ifTaken: "face-down card \(slot) tapped out of turn (\(phase))", { playBlind(index: slot) })
    }

    /// Makes a tap the game must refuse. Nil if nothing moved: not the table, not what is shown or waiting to be
    /// shown, not the turn, not what is picked, and nothing was said. Otherwise the line that fails the game.
    private func simBug(ifTaken what: String, _ tap: () -> Void) -> String? {
        let before = (table: table, shown: displayTable, decisions: turnDecisions, waiting: pendingSteps, turn: turnNumber,
                      raised: selectedCards, pick: swapPick, swap: swapArrangement, armed: isPickUpArmed, said: Self.simSpokenCount)
        tap()
        let refused = table == before.table && displayTable == before.shown && turnDecisions == before.decisions
            && pendingSteps == before.waiting && turnNumber == before.turn && selectedCards == before.raised
            && swapPick == before.pick && swapArrangement == before.swap && isPickUpArmed == before.armed
        guard refused else { return "BUG: Idiot took \(what)" }
        guard Self.simSpokenCount == before.said else { return "BUG: Idiot refused \(what) and told VoiceOver \"\(Self.simSpoken.last ?? "")\"" }
        return nil
    }

    /// A turn that was sent has something to say for itself: the whole conversation is notified with it.
    private func simBugIfUnsaid(since turn: Int) -> String? {
        guard turnNumber != turn, lastMoveSummary?.isEmpty != false else { return nil }
        return "BUG: Idiot sent turn \(turnNumber) with no summary of the move"
    }

    var simResult: String { "idiot=\(table.idiotSeat.map(String.init) ?? "-") order=\(table.finishOrder)" }

    var simSummary: String {
        "idiot turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) rules=\(table.rules) actor=\(table.actor.map(String.init) ?? "-") hands=\(table.hands.map(\.count)) pile=\(table.pile.count) stock=\(table.stock.count) out=\(table.finishOrder) raised=\(selectedCards.count) swapping=\(swapArrangement != nil) picked=\(swapPick != nil) armed=\(isPickUpArmed) pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase) headToHead=\(is1v1)"
    }
}

extension IdiotManager {
    /// The last few things handed to VoiceOver, newest last, whether or not it is running: `postAnnouncement` notes
    /// each one here in debug builds. No tester has VoiceOver's ear, and a refusal that talks, or a move played
    /// back in the wrong words, shows nowhere else.
    private(set) static var simSpoken: [String] = []
    private(set) static var simSpokenCount = 0

    static func simHeard(_ text: String) {
        simSpoken = Array((simSpoken + [text]).suffix(40))
        simSpokenCount += 1
    }
}
#endif
