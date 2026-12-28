//
//  HeartsText.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Player-facing Hearts strings that only the views use. The seat and card names, the move summaries and what
/// VoiceOver hears live beside the manager, in `HeartsNarration.swift`.
extension HeartsManager {

    /// The game by name. The catalog's "Hearts" is the suit, which many languages inflect or number differently
    /// from the game ("Cœur" against "Cœurs", "Червей" against "Червы").
    static var gameName: String {
        String(localized: "game.hearts.title", defaultValue: "Hearts", comment: "The card game Hearts by its name, not the suit: its Voice Control label on the bubbles, and the title the menu can show for it")
    }

    /// The hand-results panel for a scored hand (SPEC §5.4): every seat's captured points, what they added, and the new total.
    func handResultsContent(id: Int, result: HeartsHandResult) -> HeartsHandResultsContent {
        let rows = (0..<4).map { relative -> HeartsHandResultsContent.Row in
            let seat = (viewerSeat + relative) % 4
            return HeartsHandResultsContent.Row(
                id: relative,
                label: seatName(seat),
                taken: Self.pointsText(result.points[seat]),
                delta: result.scoreDelta[seat],
                total: result.totalsAfter[seat])
        }
        // The target was reached with the lowest total shared: say why another hand is being dealt.
        let note = result.isTieBreak
            ? String(localized: "Tied for the lowest score. One more hand!", comment: "Hearts hand results note: a player reached the target score, but two or more players share the lowest total, so another hand is played to break the tie")
            : nil
        guard let shooter = result.moonShooter else {
            return HeartsHandResultsContent(id: id, result: result, headline: nil, subheadline: nil, note: note, rows: rows)
        }
        return HeartsHandResultsContent(
            id: id,
            result: result,
            headline: shooter == mySeat
                ? String(localized: "You shot the moon!", comment: "Hearts hand results headline: the local player captured every penalty point in the hand")
                : String(localized: "\(seatName(shooter)) shot the moon!", comment: "Hearts hand results headline: another seat captured every penalty point. %@ is the seat name, e.g. Left Opponent or Player 2 (never the word You)"),
            subheadline: String(localized: "Everyone else +26", comment: "Hearts hand results: the penalty every seat except the moon shooter receives"),
            note: note,
            rows: rows)
    }

    /// The four final totals, the lowest (the winner) first: "Left Opponent: 21".
    var standingsLines: [String] {
        standings.map { Self.labeled(seatName($0), displayTable.scores[$0].formatted()) }
    }

    /// VoiceOver phrase for the points a seat has captured so far in the hand being played.
    static func pointsThisHand(_ points: Int) -> String {
        String(localized: "Points this hand: \(points)", comment: "Hearts VoiceOver: how many penalty points a seat has captured so far in the hand being played")
    }

    /// VoiceOver label for a face-down hand.
    static func cardsLabel(_ owner: String, _ count: Int) -> String {
        String(localized: "\(owner). Cards: \(count)", comment: "Hearts VoiceOver label for a face-down hand. %@ is whose it is (e.g. Left Opponent), %lld how many cards it holds")
    }

    /// VoiceOver's word for the seat that dealt the hand being played: the three other seats' columns say it, and the
    /// score board says it for the viewer's own seat.
    static var dealerText: String {
        String(localized: "Dealer", comment: "Hearts VoiceOver: this seat dealt the hand being played")
    }

    /// What VoiceOver reads for a seat's column besides its cards: its points this hand, that it dealt, that the table is waiting on it.
    func seatAccessibilityValue(_ seat: Int) -> String {
        var parts = [Self.pointsThisHand(displayTable.handPoints.indices.contains(seat) ? displayTable.handPoints[seat] : 0)]
        if seat == displayTable.dealer {
            parts.append(Self.dealerText)
        }
        if sessionID != nil, lobbyIsFull, !displayTable.isOver, displayTable.actor == seat {
            parts.append(String(localized: "Their turn", comment: "Hearts VoiceOver: the table is waiting on this seat to pass or play"))
        }
        return Self.listed(parts)
    }
}
