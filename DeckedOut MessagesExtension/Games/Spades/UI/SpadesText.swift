//
//  SpadesText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// What a seat's badge shows: its bid while the bidding goes round, then its own tricks against that bid,
/// so a Nil that has already been broken can be seen at a glance.
struct SpadesSeatBadge: Equatable {
    let text: String        // "Bid 4" or "Nil" while bidding, then "2/4" or "Nil"
    let tricksTaken: String? // the count beside a Nil that took a trick
    let isBrokenNil: Bool
    let spoken: String      // for VoiceOver: the bid, then the tricks taken
}

/// Player-facing Spades strings and the seat/team helpers views share. The seat names, and the words for a move,
/// are with the manager (Logic/SpadesNarration.swift).
extension SpadesManager {

    /// The game by name. The catalog's "Spades" is the suit, which several languages word differently from the
    /// game ("עלה" against "ספיידס", "Пик" against "Пики", "黑桃" against "黑桃牌").
    static var gameName: String {
        String(localized: "game.spades.title", defaultValue: "Spades", comment: "The card game Spades by its name, not the suit: its Voice Control label on the bubbles, and the title the menu can show for it")
    }

    /// A team's index counted from the viewer's own team (0), which drives its colour and glyph.
    func relativeTeam(ofSeat seat: Int) -> Int {
        (seat - viewerSeat + 4) % 2
    }

    /// Score board lane label for a team, counted from the viewer's team.
    func laneLabel(forRelativeTeam relative: Int) -> String {
        if mySeat == nil { return Self.teamName((viewerSeat + relative) % 2) }
        return relative == 0
            ? String(localized: "Your Team", comment: "Spades score board lane for the player's partnership")
            : String(localized: "Opponents", comment: "Spades score board lane for the other partnership")
    }

    /// A seat's bid, and once the play has started the tricks it has taken itself; nil until it has bid.
    func seatBadge(forSeat seat: Int) -> SpadesSeatBadge? {
        let table = displayTable
        guard table.bids.indices.contains(seat), table.tricksWon.indices.contains(seat), let bid = table.bids[seat] else { return nil }
        let name = Self.bidName(bid)
        guard table.phase == .playing else {
            return SpadesSeatBadge(text: name, tricksTaken: nil, isBrokenNil: false, spoken: name)
        }
        let taken = table.tricksWon[seat]
        let spoken = name + ", " + String(localized: "Tricks: \(taken)", comment: "Spades VoiceOver: how many tricks a seat has taken so far this hand")
        switch bid {
        case .nilBid:
            return SpadesSeatBadge(text: name, tricksTaken: taken > 0 ? taken.formatted() : nil, isBrokenNil: taken > 0, spoken: spoken)
        case .tricks(let count):
            return SpadesSeatBadge(
                text: String(localized: "\(taken)/\(count)", comment: "Spades score board: tricks a team has taken so far this hand over its team bid, e.g. 3/5"),
                tricksTaken: nil, isBrokenNil: false, spoken: spoken)
        }
    }

    /// Whether the table is waiting on `seat`. Nobody is to act before every seat is taken.
    func isAwaited(_ seat: Int) -> Bool {
        lobbyIsFull && !isJoiningPhase && displayTable.actor == seat
    }

    /// "Waiting for Partner…": the other seat the table on screen is waiting on, for a seated player. Someone
    /// watching isn't waiting on anyone, and has the lit seat to go by.
    var waitingStatus: String? {
        guard mySeat != nil, lobbyIsFull, !isJoiningPhase else { return nil }
        return Self.waitingStatus(for: displayTable, viewerSeat: mySeat)
    }

    /// What VoiceOver adds to a seat: that it dealt, what it bid and took, and that the table is waiting on it.
    func seatSpokenState(_ seat: Int) -> String {
        var parts: [String] = []
        if seat == displayTable.dealer { parts.append(String(localized: "Dealer", comment: "Spades VoiceOver: this seat dealt the hand")) }
        if let badge = seatBadge(forSeat: seat) { parts.append(badge.spoken) }
        if isAwaited(seat), seat != mySeat { parts.append(String(localized: "To play", comment: "Spades VoiceOver: the table is waiting on this seat to bid or play a card")) }
        return parts.formatted(.list(type: .and, width: .narrow))
    }

    /// A team's bid and tricks for the hand in progress, once bidding is done: what the score board shows ("3/5",
    /// or "3/5 + Nil" when a partner bid Nil) and what VoiceOver says for it.
    func tricksLine(forTeam team: Int) -> (shown: String, spoken: String)? {
        let table = displayTable
        guard table.phase == .playing else { return nil }
        let seats = [team, team + 2]
        let bid = seats.reduce(0) { sum, seat in
            if case .tricks(let n)? = table.bids[seat] { return sum + n }
            return sum
        }
        let taken = seats.reduce(0) { $0 + table.tricksWon[$1] }
        let hasNil = seats.contains { table.bids[$0] == .nilBid }
        let base = String(localized: "\(taken)/\(bid)", comment: "Spades score board: tricks a team has taken so far this hand over its team bid, e.g. 3/5")
        let spokenBase = String(localized: "Bid \(bid) · Took \(taken)", comment: "Spades hand results: a team's bid and the tricks it took. First %lld is the team bid, second the tricks taken")
        guard hasNil else { return (base, spokenBase) }
        return (String(localized: "\(base) + Nil", comment: "Spades score board: a team's tricks line when one partner also bid Nil. %@ is the tricks line, e.g. 3/5"),
                String(localized: "\(spokenBase) + Nil", comment: "Spades score board: a team's tricks line when one partner also bid Nil. %@ is the tricks line, e.g. 3/5"))
    }

    /// The hand-results panel for a scored hand (SPEC §5.4): everything in it comes from the scoring step itself.
    func handResultsContent(for scored: SpadesScoredHand) -> SpadesHandResultsContent {
        let results = scored.results, after = scored.after
        let teams = (0..<2).map { relative -> SpadesHandResultsContent.Team in
            let team = (myTeam + relative) % 2
            let result = results[team]
            let seats = [team, team + 2]

            var lines: [String] = []
            if result.teamBid > 0 {
                lines.append(result.teamTricks >= result.teamBid
                    ? String(localized: "Made \(result.teamBid), \(Self.signed(result.contractPoints))", comment: "Spades hand results: a team took at least as many tricks as it bid. First %lld is the team bid, second is the signed points, e.g. +50")
                    : String(localized: "Set, \(Self.signed(result.contractPoints))", comment: "Spades hand results: a team took fewer tricks than it bid. %@ is the signed points lost, e.g. -60"))
            }
            if result.bagPoints > 0 {
                lines.append(String(localized: "+\(result.bagPoints) bags", comment: "Spades hand results: overtricks that each score a point and go into the team's sandbag count. %lld is how many"))
            }
            for seat in seats where after.bids[seat] == .nilBid {
                lines.append(after.tricksWon[seat] == 0
                    ? String(localized: "Nil made, \(Self.signed(100))", comment: "Spades hand results: a player who bid Nil took no tricks. %@ is the signed bonus, e.g. +100")
                    : String(localized: "Nil broken, \(Self.signed(-100))", comment: "Spades hand results: a player who bid Nil took a trick. %@ is the signed penalty, e.g. -100"))
            }
            if result.sandbagPenalty != 0 {
                lines.append(String(localized: "Bags reset, \(Self.signed(result.sandbagPenalty))", comment: "Spades hand results: ten sandbags were reached, which costs the team points. %@ is the signed penalty, e.g. -100"))
            }

            return SpadesHandResultsContent.Team(
                id: relative,
                label: laneLabel(forRelativeTeam: relative),
                headline: String(localized: "Bid \(result.teamBid) · Took \(result.teamTricks)", comment: "Spades hand results: a team's bid and the tricks it took. First %lld is the team bid, second the tricks taken"),
                lines: lines,
                handTotal: Self.signed(result.total),
                isLoss: result.total < 0,
                bagsText: String(localized: "Bags: \(result.bagsAfter)", comment: "Spades: how many sandbags a team is carrying"))
        }
        return SpadesHandResultsContent(hand: scored, teams: teams)
    }

    /// Points as the hand moved them, with their sign, in the reader's own digits.
    static func signed(_ points: Int) -> String {
        points.formatted(.number.sign(strategy: .always(includingZero: false)))
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Spades VoiceOver label for a face-down hand. %@ is whose it is (e.g. Partner), %lld how many cards it holds")
    }

    /// Who won the finished game on screen, in words; nil until it is over. The headline of the win screen and of a
    /// watcher's result, and what the score board says to VoiceOver for the crown (the win screen can be put away).
    var resultText: String? {
        guard displayIsGameOver else { return nil }
        return displayTable.winningTeam.map { winnerText(forTeam: $0) }
    }

    /// Both teams' final scores, the winners first: "Team 1: 559".
    var finalScoreLines: [String] {
        let winner = displayTable.winningTeam ?? myTeam
        return [winner, 1 - winner].map { team in
            Self.labeled(laneLabel(forRelativeTeam: (team - myTeam + 2) % 2), displayTable.scores[team].formatted())
        }
    }
}
