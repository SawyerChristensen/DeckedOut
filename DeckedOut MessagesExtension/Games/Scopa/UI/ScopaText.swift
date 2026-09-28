//
//  ScopaText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// Player-facing Scopa strings and the seat/team helpers views share. Seat names are relative to the viewer.
extension ScopaManager {

    /// A team's index counted from the viewer's own team (0), which drives its colour and glyph.
    func relativeTeam(ofTeam team: Int) -> Int {
        let count = displayTable.teamCount
        return (team - viewerTeam + count) % count
    }

    func relativeTeam(ofSeat seat: Int) -> Int {
        relativeTeam(ofTeam: displayTable.team(of: seat))
    }

    func seatName(_ seat: Int) -> String {
        Self.seatName(seat, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// `viewerSeat` is nil for a group member watching without a seat.
    static func seatName(_ seat: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat else { return String(localized: "Player \(seat + 1)", comment: "Seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
        let offset = (seat - viewerSeat + playerCount) % playerCount
        switch (offset, playerCount) {
        case (0, _):     return String(localized: "You", comment: "Seat name for the local player")
        case (1, 2):     return String(localized: "Opponent", comment: "Seat name for the only other player in a two-player game")
        case (1, _):     return String(localized: "Left Opponent", comment: "Seat name for the opponent on the player's left (next to play after them)")
        case (2, 4):     return String(localized: "Partner", comment: "Seat name for the teammate sitting across the table")
        default:         return String(localized: "Right Opponent", comment: "Seat name for the opponent on the player's right (plays just before them)")
        }
    }

    /// Scoreboard label for a team. Two and three players play for themselves, so a team is a seat; four pair up.
    func teamLabel(_ team: Int) -> String {
        Self.teamLabel(team, playerCount: playerCount, viewerSeat: mySeat)
    }

    static func teamLabel(_ team: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard playerCount == 4 else { return seatName(team, playerCount: playerCount, viewerSeat: viewerSeat) }
        guard let viewerSeat else {
            return String(localized: "Team \(team + 1)", comment: "Scoreboard label for a partnership, shown to a watcher. %lld is 1 or 2")
        }
        return team == viewerSeat % 2
            ? String(localized: "Your Team", comment: "Scoreboard label for the player's partnership")
            : String(localized: "Opponents", comment: "Scoreboard label for the other partnership")
    }

    /// The teams in scoreboard order: the viewer's own first, then clockwise.
    var teamsFromViewer: [Int] {
        (0..<displayTable.teamCount).map { (viewerTeam + $0) % displayTable.teamCount }
    }

    /// The round-results panel's columns for a scored round, the viewer's team first. Read before the step commits.
    func roundResultsContent(id: Int, result: ScopaRoundResult) -> ScopaResultsContent {
        let dash = "–"
        let teams = teamsFromViewer.map { team -> ScopaResultsContent.Team in
            let round = result.teams[team]
            let cells = [
                ScopaResultsContent.Cell(text: "\(round.cards)", earnedPoint: round.carte > 0),
                ScopaResultsContent.Cell(text: "\(round.coins)", earnedPoint: round.denari > 0),
                ScopaResultsContent.Cell(text: round.hasSettebello ? "✓" : dash, earnedPoint: round.settebello > 0),
                ScopaResultsContent.Cell(text: round.primiera.map(String.init) ?? dash, earnedPoint: round.primieraPoint > 0),
                ScopaResultsContent.Cell(text: "\(round.scope)", earnedPoint: round.scope > 0)
            ]
            let label = teamLabel(team)
            let rows = zip(ScopaResultsContent.rowLabels, cells).map { Self.labeled($0, $1.text) }
            let spoken = ([label] + rows + [String(localized: "\(round.total) points", comment: "VoiceOver: the points a team scored this Scopa round. %lld is how many")]).joined(separator: ". ")
            return ScopaResultsContent.Team(id: relativeTeam(ofTeam: team), label: label, cells: cells, total: round.total, spoken: spoken)
        }
        return ScopaResultsContent(id: id, teams: teams)
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "VoiceOver announcement joining a name and what it has, e.g. 'Your Team: 7'")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "VoiceOver label for a face-down hand. %@ is whose it is (e.g. Opponent), %lld how many cards it holds")
    }
}
