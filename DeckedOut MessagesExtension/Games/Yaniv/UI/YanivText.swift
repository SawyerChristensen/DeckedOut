//
//  YanivText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Player-facing Yaniv strings and the seat helpers views share. Seat names are relative to the viewer.
extension YanivManager {

    /// A seat's position counted clockwise from the viewer (0 = the viewer), for 2-5 seats.
    func relativeSeat(of seat: Int) -> Int {
        (seat - viewerSeat + playerCount) % playerCount
    }

    /// Same vocabulary as Idiot's `seatName` (`You`, `Opponent`, `Left/Right Opponent`, `Player %lld`): with 5
    /// players the two seats that aren't an immediate neighbor have no directional name, so they fall back to
    /// `Player %lld` even though they're seated (not just watching).
    func seatName(_ seat: Int) -> String {
        guard mySeat != nil else {
            return String(localized: "Player \(seat + 1)", comment: "Yaniv seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
        let relative = relativeSeat(of: seat)
        if relative == 0 { return String(localized: "You", comment: "Yaniv seat name for the local player") }
        switch playerCount {
        case 2:
            return String(localized: "Opponent", comment: "Yaniv seat name for the other player in a 2-player game")
        case 3:
            return relative == 1
                ? String(localized: "Left Opponent", comment: "Yaniv seat name for the opponent on the player's left (next to play after them)")
                : String(localized: "Right Opponent", comment: "Yaniv seat name for the opponent on the player's right (plays just before them)")
        case 4:
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Yaniv seat name for the opponent on the player's left (next to play after them)")
            case 2:  return String(localized: "Opponent", comment: "Yaniv seat name for the opponent sitting across the table")
            default: return String(localized: "Right Opponent", comment: "Yaniv seat name for the opponent on the player's right (plays just before them)")
            }
        default: // 5
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Yaniv seat name for the opponent on the player's left (next to play after them)")
            case 4:  return String(localized: "Right Opponent", comment: "Yaniv seat name for the opponent on the player's right (plays just before them)")
            default: return String(localized: "Player \(seat + 1)", comment: "Yaniv seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
            }
        }
    }

    /// A joker has no `Card` to name, so it gets its own fixed word.
    static func cardName(_ card: YanivCard) -> String {
        guard let base = card.card else {
            return String(localized: "Joker", comment: "Voice Control/VoiceOver name for a Yaniv joker card")
        }
        return String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), base.rank.localizedName, base.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "Yaniv VoiceOver announcement joining a name and what it has, e.g. 'Left Opponent: 5 cards'")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Yaniv VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }
}
