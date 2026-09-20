//
//  EuchreText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Player-facing Euchre strings and the seat/team helpers views share. Seat names are relative to the viewer.
extension EuchreManager {

    /// A team's index counted from the viewer's own team (0), which drives its colour and glyph.
    func relativeTeam(ofSeat seat: Int) -> Int {
        (seat - viewerSeat + 4) % 2
    }

    func seatName(_ seat: Int) -> String {
        guard mySeat != nil else { return String(localized: "Player \(seat + 1)", comment: "Euchre seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
        switch (seat - viewerSeat + 4) % 4 {
        case 0:  return String(localized: "You", comment: "Euchre seat name for the local player")
        case 1:  return String(localized: "Left Opponent", comment: "Euchre seat name for the opponent on the player's left (next to play after them)")
        case 2:  return String(localized: "Partner", comment: "Euchre seat name for the teammate sitting across the table")
        default: return String(localized: "Right Opponent", comment: "Euchre seat name for the opponent on the player's right (plays just before them)")
        }
    }

    /// Score board lane label for a team, counted from the viewer's team.
    func laneLabel(forRelativeTeam relative: Int) -> String {
        if mySeat == nil {
            return String(localized: "Team \((viewerSeat + relative) % 2 + 1)", comment: "Euchre score board lane for a partnership, shown to a watcher. %lld is 1 or 2")
        }
        return relative == 0
            ? String(localized: "Your Team", comment: "Euchre score board lane for the player's partnership")
            : String(localized: "Opponents", comment: "Euchre score board lane for the other partnership")
    }

    /// Tricks a team has won so far this hand, or nil outside the play.
    func tricksTaken(forTeam team: Int) -> Int? {
        let table = displayTable
        guard table.phase == .playing else { return nil }
        return table.tricksWon[team] + table.tricksWon[team + 2]
    }

    /// The word on a maker's plate beside the trump glyph when they go alone.
    var aloneText: String {
        String(localized: "Alone", comment: "Euchre badge on the player who named trump and is playing without their partner")
    }

    /// The transient pill on a seat that declined the up-card or the chance to name trump.
    var passText: String { String(localized: Self.passLabel) }

    /// "Pass" as declining, under its own key so it isn't translated as Hearts' "Pass" (handing cards over).
    static let passLabel = LocalizedStringResource("euchre.pass", defaultValue: "Pass", comment: "Euchre: decline the up-card or the chance to name trump (button, pill, Voice Control label). English is \"Pass\"; kept apart from Hearts' \"Pass\", which hands cards over")

    /// The banner shown when all four seats passed twice and the hand is thrown in.
    var thrownInText: String {
        String(localized: "Everyone passed", comment: "Euchre banner shown when every seat passed in both bidding rounds and the hand is redealt")
    }

    /// VoiceOver text for what a seat has committed to: the trump they named, or nothing before that.
    func callText(forSeat seat: Int) -> String? {
        let table = displayTable
        guard table.maker == seat, let trump = table.trump else { return nil }
        return table.alone
            ? String(localized: "Trump \(trump.localizedName), alone", comment: "Euchre VoiceOver: the suit a seat named as trump while going alone. %@ is the suit")
            : String(localized: "Trump \(trump.localizedName)", comment: "Euchre VoiceOver: the suit a seat named as trump. %@ is the suit")
    }

    /// The hand-results panel's content. The scoring team gets the points; the other team's row reads +0.
    func handResultsContent(id: Int, result: EuchreHandResult) -> EuchreHandResultsContent {
        let headline: String
        if result.euchred {
            headline = String(localized: "Euchred!", comment: "Euchre hand results headline: the team that named trump took fewer than three tricks, so the defenders score")
        } else if result.makerTricks == 5 {
            headline = result.alone
                ? String(localized: "Alone march!", comment: "Euchre hand results headline: a player who went alone took all five tricks, worth four points")
                : String(localized: "March!", comment: "Euchre hand results headline: the team that named trump took all five tricks, worth two points")
        } else {
            headline = String(localized: "Made it", comment: "Euchre hand results headline: the team that named trump took at least three tricks")
        }

        let makerTeam = result.maker % 2
        let trumpText = result.alone
            ? String(localized: "Trump \(result.trump.localizedName), alone", comment: "Euchre VoiceOver: the suit a seat named as trump while going alone. %@ is the suit")
            : String(localized: "Trump \(result.trump.localizedName)", comment: "Euchre VoiceOver: the suit a seat named as trump. %@ is the suit")

        let teams = (0..<2).map { relative -> EuchreHandResultsContent.Team in
            let team = (myTeam + relative) % 2
            let tricks = team == makerTeam ? result.makerTricks : result.defenderTricks
            return EuchreHandResultsContent.Team(
                id: relative,
                label: laneLabel(forRelativeTeam: relative),
                tricksText: String(localized: "Tricks: \(tricks)", comment: "Euchre: how many tricks a team has won this hand. %lld is the number"),
                points: team == result.scoringTeam ? result.points : 0,
                totalText: String(localized: "Total: \(result.scoresAfter[team])", comment: "Euchre hand results: a team's running score after this hand. %lld is the score"))
        }
        return EuchreHandResultsContent(id: id, headline: headline, detail: Self.labeled(seatName(result.maker), trumpText), teams: teams)
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "Euchre VoiceOver announcement joining a name and what it has, e.g. 'Your Team: 7'")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Euchre VoiceOver label for a face-down hand. %@ is whose it is (e.g. Partner), %lld how many cards it holds")
    }
}
