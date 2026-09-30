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
        Self.seatName(seat, playerCount: playerCount, viewerSeat: mySeat)
    }

    /// `viewerSeat` is nil for a group member watching without a seat. Static so a transcript bubble (which has no
    /// `YanivManager` instance bound to its own `YanivV2GameState`) can share the exact same naming, like Scopa's/Whot's.
    static func seatName(_ seat: Int, playerCount: Int, viewerSeat: Int?) -> String {
        guard let viewerSeat else {
            return String(localized: "Player \(seat + 1)", comment: "Yaniv seat name shown to a group member watching a game they have no seat in. %lld is the seat number")
        }
        let relative = (seat - viewerSeat + playerCount) % playerCount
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

    /// The round-results panel's rows for a scored round (SPEC §5.4), the viewer's seat first (skipped if the
    /// viewer's own seat was already eliminated entering this round). Read before the step commits.
    func roundResultsContent(id: Int, result: YanivRoundResult) -> YanivResultsContent {
        let rows = (0..<playerCount).compactMap { relative -> YanivResultsContent.Row? in
            let seat = (viewerSeat + relative) % playerCount
            guard let handTotal = result.handTotals[seat], let delta = result.deltas[seat] else { return nil }
            var tagParts: [String] = []
            if seat == result.callerSeat && result.isAsaf {
                tagParts.append(String(localized: "+30 Asaf", comment: "Yaniv round results tag on the caller's row: their Yaniv call failed (someone tied or beat their hand total), so they take a 30-point penalty instead of scoring 0"))
            }
            if result.newlyEliminated.contains(seat) {
                tagParts.append(String(localized: "Eliminated", comment: "Yaniv round results tag: this seat's cumulative score crossed the elimination threshold this round"))
            }
            return YanivResultsContent.Row(
                id: relative,
                label: seatName(seat),
                handCaption: String(localized: "Hand: \(handTotal)", comment: "Yaniv round results: the point value of a seat's hand when the round ended. %lld is the total"),
                delta: delta,
                total: result.scoresAfter[seat],
                tag: tagParts.isEmpty ? nil : tagParts.joined(separator: " · "))
        }
        return YanivResultsContent(id: id, rows: rows)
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
