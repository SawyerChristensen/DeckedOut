//
//  WhotText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Player-facing Whot strings and the seat helpers views share. Seat names are relative to the viewer.
extension WhotManager {

    /// A seat's position counted clockwise from the viewer (0 = the viewer), for 2-5 seats.
    func relativeSeat(of seat: Int) -> Int {
        (seat - viewerSeat + playerCount) % playerCount
    }

    /// SPEC §3: `You`, `Opponent`, `Left/Right Opponent`, `Player %lld` — copies `IdiotManager.seatName`'s shape
    /// verbatim (same 2-5 seat range, same vocabulary need, no partner case).
    func seatName(_ seat: Int) -> String {
        Self.seatName(seat, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// `viewerSeat` is nil for a group member watching without a seat. Static so a transcript bubble (which has no
    /// `WhotManager` instance bound to its own `WhotV2GameState`) can share the exact same naming, like Scopa's.
    static func seatName(_ seat: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat else {
            return String(localized: "Player \(seat + 1)", comment: "Whot seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
        let relative = (seat - viewerSeat + playerCount) % playerCount
        if relative == 0 { return String(localized: "You", comment: "Whot seat name for the local player") }
        switch playerCount {
        case 2:
            return String(localized: "Opponent", comment: "Whot seat name for the other player in a 2-player game")
        case 3:
            return relative == 1
                ? String(localized: "Left Opponent", comment: "Whot seat name for the opponent on the player's left (next to play after them)")
                : String(localized: "Right Opponent", comment: "Whot seat name for the opponent on the player's right (plays just before them)")
        case 4:
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Whot seat name for the opponent on the player's left (next to play after them)")
            case 2:  return String(localized: "Opponent", comment: "Whot seat name for the opponent sitting across the table")
            default: return String(localized: "Right Opponent", comment: "Whot seat name for the opponent on the player's right (plays just before them)")
            }
        default: // 5
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Whot seat name for the opponent on the player's left (next to play after them)")
            case 4:  return String(localized: "Right Opponent", comment: "Whot seat name for the opponent on the player's right (plays just before them)")
            default: return String(localized: "Player \(seat + 1)", comment: "Whot seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
            }
        }
    }

    /// Voice Control/VoiceOver name for a card, e.g. "Circle 4", or "Whot" for a wild card.
    static func cardName(_ card: WhotCard) -> String {
        guard let suit = card.suit else {
            return String(localized: "Whot", comment: "Voice Control/VoiceOver name for a wild Whot card")
        }
        return String(localized: "\(suit.localizedName) \(card.number)", comment: "Voice Control/VoiceOver name for a Whot card, e.g. 'Circle 4'. %@ is the suit name (Circle/Triangle/Cross/Square/Star), %lld the number")
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "Whot VoiceOver announcement joining a name and what it has, e.g. 'Left Opponent: 5 cards'")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Whot VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }
}
