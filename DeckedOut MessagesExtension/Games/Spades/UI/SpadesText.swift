//
//  SpadesText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Player-facing Spades strings and the seat/team helpers views share. Seat names are relative to the viewer.
extension SpadesManager {

    /// A team's index counted from the viewer's own team (0), which drives its colour and glyph.
    func relativeTeam(ofSeat seat: Int) -> Int {
        (seat - viewerSeat + 4) % 2
    }

    func seatName(_ seat: Int) -> String {
        guard mySeat != nil else { return String(localized: "Player \(seat + 1)", comment: "Spades seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
        switch (seat - viewerSeat + 4) % 4 {
        case 0:  return String(localized: "You", comment: "Spades seat name for the local player")
        case 1:  return String(localized: "Left Opponent", comment: "Spades seat name for the opponent on the player's left (next to play after them)")
        case 2:  return String(localized: "Partner", comment: "Spades seat name for the teammate sitting across the table")
        default: return String(localized: "Right Opponent", comment: "Spades seat name for the opponent on the player's right (plays just before them)")
        }
    }

    /// Score board lane label for a team, counted from the viewer's team.
    func laneLabel(forRelativeTeam relative: Int) -> String {
        if mySeat == nil {
            return String(localized: "Team \((viewerSeat + relative) % 2 + 1)", comment: "Spades score board lane for a partnership, shown to a watcher. %lld is 1 or 2")
        }
        return relative == 0
            ? String(localized: "Your Team", comment: "Spades score board lane for the player's partnership")
            : String(localized: "Opponents", comment: "Spades score board lane for the other partnership")
    }

    /// What a seat bid this hand, or nil while it hasn't yet.
    func bidText(forSeat seat: Int) -> String? {
        guard displayTable.bids.indices.contains(seat), let bid = displayTable.bids[seat] else { return nil }
        switch bid {
        case .nilBid:          return String(localized: "Nil", comment: "Spades: a bid to take no tricks at all")
        case .tricks(let n):   return String(localized: "Bid \(n)", comment: "Spades label for what a seat bid this hand. %lld is the number of tricks, 1 to 13")
        }
    }

    /// A team's running "tricks taken / team bid" line for the hand in progress, once bidding is done.
    func tricksLine(forTeam team: Int) -> String? {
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
        return hasNil ? String(localized: "\(base) + Nil", comment: "Spades score board: a team's tricks line when one partner also bid Nil. %@ is the tricks line, e.g. 3/5") : base
    }

    /// The hand-results panel for a scored hand (SPEC §5.4). Call it before the step is committed: the running bag counts are read off `displayTable`.
    func handResultsContent(id: Int, results: [SpadesHandResult], after: SpadesTable) -> SpadesHandResultsContent {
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
            let bagsBefore = displayTable.bags[team]
            let penalty = result.bagsAfter != bagsBefore + result.bagPoints
            if penalty {
                lines.append(String(localized: "Bags reset, \(Self.signed(-100))", comment: "Spades hand results: ten sandbags were reached, which costs the team points. %@ is the signed penalty, e.g. -100"))
            }

            return SpadesHandResultsContent.Team(
                id: relative,
                label: laneLabel(forRelativeTeam: relative),
                headline: String(localized: "Bid \(result.teamBid) · Took \(result.teamTricks)", comment: "Spades hand results: a team's bid and the tricks it took. First %lld is the team bid, second the tricks taken"),
                lines: lines,
                handTotal: result.contractPoints + result.bagPoints + result.nilPoints + (penalty ? -100 : 0),
                bagsText: String(localized: "Bags: \(result.bagsAfter)", comment: "Spades: how many sandbags a team is carrying"))
        }
        return SpadesHandResultsContent(id: id, teams: teams)
    }

    private static func signed(_ points: Int) -> String {
        points > 0 ? "+\(points)" : "\(points)"
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "Spades VoiceOver announcement joining a name and what it has, e.g. 'Your Team: 210'")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Spades VoiceOver label for a face-down hand. %@ is whose it is (e.g. Partner), %lld how many cards it holds")
    }
}
