//
//  HeartsViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5.3). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum HeartsFrameSlot: Hashable {
    case playerCard(Int)                        // keyed by card.id, so sorting never retargets a flight
    case opponentSlot(seat: Int, index: Int)    // a face-down fan's slot
    case trickSlot(seat: Int)                   // where that seat's card lies in the trick
    case passZone(seat: Int)                    // where a seat's 3 passed cards fly to and from
    case scoreLane(seat: Int)                   // the scoreboard marker a won trick sweeps to
}

/// The four seats' colours and glyphs, counted clockwise from the viewer (0 = the viewer). Nobody is partnered, so every seat gets its own.
enum HeartsSeatStyle {
    static func color(forRelativeSeat relative: Int) -> Color {
        switch relative {
        case 0:  return CribbageSeatStyle.color(forRelativeTeam: 0) // red
        case 1:  return CribbageSeatStyle.color(forRelativeTeam: 1) // light blue
        case 2:  return CribbageSeatStyle.color(forRelativeTeam: 2) // gold
        default: return Color(red: 0.42, green: 0.82, blue: 0.5)    // green
        }
    }

    static func glyph(forRelativeSeat relative: Int) -> String {
        switch relative {
        case 0:  return "circle.fill"
        case 1:  return "square.fill"
        case 2:  return "triangle.fill"
        default: return "diamond.fill"
        }
    }
}

/// A card travelling between two anchors in the top overlay layer.
struct HeartsFlyingCard: Identifiable {
    let id: Int
    let card: Card
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
}
