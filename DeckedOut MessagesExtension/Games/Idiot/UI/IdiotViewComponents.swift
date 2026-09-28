//
//  IdiotViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5.3). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum IdiotFrameSlot: Hashable {
    case playerCard(Int)                          // hand card, keyed by card.id, so sorting never retargets a flight
    case playerUp(Int)                             // the viewer's own face-up cards, keyed by card.id
    case playerBlind(Int)                          // the viewer's own face-down slots, 0...2
    case opponentSlot(seat: Int, index: Int)       // a face-down hand fan's slot
    case opponentUp(seat: Int, index: Int)         // an opponent's face-up cards
    case opponentBlind(seat: Int, index: Int)      // an opponent's face-down slots, 0...2
    case pile, stock
}

/// Up to 5 seats' colours and glyphs, counted clockwise from the viewer (0 = the viewer). Nobody is partnered, so
/// every seat gets its own, like `HeartsSeatStyle` (which only covers 4).
enum IdiotSeatStyle {
    static func color(forRelativeSeat relative: Int) -> Color {
        switch relative {
        case 0:  return CribbageSeatStyle.color(forRelativeTeam: 0) // red
        case 1:  return CribbageSeatStyle.color(forRelativeTeam: 1) // light blue
        case 2:  return CribbageSeatStyle.color(forRelativeTeam: 2) // gold
        case 3:  return Color(red: 0.42, green: 0.82, blue: 0.5)    // green
        default: return Color(red: 0.72, green: 0.5, blue: 0.95)    // purple
        }
    }

    static func glyph(forRelativeSeat relative: Int) -> String {
        switch relative {
        case 0:  return "circle.fill"
        case 1:  return "square.fill"
        case 2:  return "triangle.fill"
        case 3:  return "diamond.fill"
        default: return "pentagon.fill"
        }
    }
}

/// A card travelling between two anchors in the top overlay layer.
struct IdiotFlyingCard: Identifiable {
    let id: Int
    let card: Card
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
    var redFlash: Double = 0 // an illegal blind card flashes red
}

/// Transient look of the pile's top card while `.reset`/`.burned` play (SPEC §5.3): a pulse, then a glow and a poof.
struct IdiotPileEffect: Equatable {
    var scale: CGFloat = 1
    var glow: Double = 0
    var opacity: Double = 1
}

/// The "1st"/"2nd"... capsule a seat gets once it's out (SPEC §5.3's `.finished`). It pops in with whatever animation
/// the step commit carries.
struct IdiotPlaceBadge: View {
    let place: String

    var body: some View {
        Text(verbatim: place)
            .font(.caption2.weight(.bold))
            .foregroundStyle(.black)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.winYellow))
            .transition(.scale(scale: 0.3).combined(with: .opacity))
    }
}
