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
        guard mySeat != nil else { return String(localized: "Player \(seat + 1)", comment: "Seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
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
        guard displayTable.playerCount == 4 else { return seatName(team) }
        if mySeat == nil {
            return String(localized: "Team \(team + 1)", comment: "Scoreboard label for a partnership, shown to a watcher. %lld is 1 or 2")
        }
        return team == viewerTeam
            ? String(localized: "Your Team", comment: "Scoreboard label for the player's partnership")
            : String(localized: "Opponents", comment: "Scoreboard label for the other partnership")
    }

    /// The teams in scoreboard order: the viewer's own first, then clockwise.
    var teamsFromViewer: [Int] {
        (0..<displayTable.teamCount).map { (viewerTeam + $0) % displayTable.teamCount }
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
