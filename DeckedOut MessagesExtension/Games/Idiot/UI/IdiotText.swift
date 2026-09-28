//
//  IdiotText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// Player-facing Idiot strings and the seat helpers views share. Seat names are relative to the viewer.
extension IdiotManager {

    /// A seat's position counted clockwise from the viewer (0 = the viewer), for 2-5 seats.
    func relativeSeat(of seat: Int) -> Int {
        (seat - viewerSeat + playerCount) % playerCount
    }

    /// SPEC §3: `You`, `Opponent`, `Left/Right Opponent`, `Player %lld` (reusing Hearts/Cribbage keys). With 2
    /// players the other seat is just `Opponent`; with 5, the two seats that aren't an immediate neighbor have no
    /// directional name, so they fall back to `Player %lld` even though they're seated (not just watching).
    func seatName(_ seat: Int) -> String {
        guard mySeat != nil else {
            return String(localized: "Player \(seat + 1)", comment: "Idiot seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
        let relative = relativeSeat(of: seat)
        if relative == 0 { return String(localized: "You", comment: "Idiot seat name for the local player") }
        switch playerCount {
        case 2:
            return String(localized: "Opponent", comment: "Idiot seat name for the other player in a 2-player game")
        case 3:
            return relative == 1
                ? String(localized: "Left Opponent", comment: "Idiot seat name for the opponent on the player's left (next to play after them)")
                : String(localized: "Right Opponent", comment: "Idiot seat name for the opponent on the player's right (plays just before them)")
        case 4:
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Idiot seat name for the opponent on the player's left (next to play after them)")
            case 2:  return String(localized: "Opponent", comment: "Idiot seat name for the opponent sitting across the table")
            default: return String(localized: "Right Opponent", comment: "Idiot seat name for the opponent on the player's right (plays just before them)")
            }
        default: // 5
            switch relative {
            case 1:  return String(localized: "Left Opponent", comment: "Idiot seat name for the opponent on the player's left (next to play after them)")
            case 4:  return String(localized: "Right Opponent", comment: "Idiot seat name for the opponent on the player's right (plays just before them)")
            default: return String(localized: "Player \(seat + 1)", comment: "Idiot seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
            }
        }
    }

    /// "1st"/"2nd"/... for a seat already in `finishOrder`, nil while it's still playing.
    func placeLabel(forSeat seat: Int) -> String? {
        guard let index = displayTable.finishOrder.firstIndex(of: seat) else { return nil }
        return String(localized: "Place \(index + 1)", comment: "Idiot finished-seat badge: the order this seat went out in, 1 = first out (Idiot's own seat is always last). %lld is the place number")
    }

    /// The win screen's final placings, first out to the Idiot, e.g. "Place 1: Left Opponent".
    var placingLines: [String] {
        displayTable.finishOrder.compactMap { seat in
            placeLabel(forSeat: seat).map { Self.labeled($0, seatName(seat)) }
        }
    }

    /// The pile's requirement (SPEC §2), as shown beside it: "Any card" with an empty pile or a 2 on top, otherwise
    /// the minimum strength (3...14, matching `idiotStrength`) the next play must reach.
    func requirementText(_ requirement: Int?) -> String {
        guard let requirement else {
            return String(localized: "Any card", comment: "Idiot pile requirement label: any card may be played, either the pile is empty or a 2 was just played")
        }
        return String(localized: "\(requirement) or higher", comment: "Idiot pile requirement label: the minimum card strength the next play must reach. %lld is that number (3-10 for plain cards, 11-14 for Jack-Ace)")
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "Idiot VoiceOver announcement joining a name and what it has, e.g. 'Left Opponent: 5 cards'")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Idiot VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }
}
