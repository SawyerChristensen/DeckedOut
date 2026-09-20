//
//  HeartsText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Player-facing Hearts strings and the seat helpers views share. Seat names are relative to the viewer.
extension HeartsManager {

    /// A seat's position counted clockwise from the viewer (0 = the viewer), which drives its colour and glyph.
    func relativeSeat(of seat: Int) -> Int {
        (seat - viewerSeat + 4) % 4
    }

    func seatName(_ seat: Int) -> String {
        guard mySeat != nil else { return String(localized: "Player \(seat + 1)", comment: "Hearts seat name shown to a group member watching a game they have no seat in. %lld is the seat number") }
        switch relativeSeat(of: seat) {
        case 0:  return String(localized: "You", comment: "Hearts seat name for the local player")
        case 1:  return String(localized: "Left Opponent", comment: "Hearts seat name for the opponent on the player's left (next to play after them)")
        case 2:  return String(localized: "Opponent", comment: "Hearts seat name for the opponent sitting across the table")
        default: return String(localized: "Right Opponent", comment: "Hearts seat name for the opponent on the player's right (plays just before them)")
        }
    }

    static func cardName(_ card: Card) -> String {
        String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"), card.rank.localizedName, card.suit.localizedName)
    }

    /// VoiceOver phrase for the points a seat has captured so far in the hand being played.
    static func pointsThisHand(_ points: Int) -> String {
        String(localized: "Points this hand: \(points)", comment: "Hearts VoiceOver: how many penalty points a seat has captured so far in the hand being played")
    }

    static func labeled(_ label: String, _ value: String) -> String {
        String(localized: "\(label): \(value)", comment: "Hearts VoiceOver announcement joining a name and what it has, e.g. 'Your Team: 210'")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Hearts VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }
}
