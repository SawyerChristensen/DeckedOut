//
//  YanivViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5.3). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum YanivFrameSlot: Hashable {
    case handCard(Int)                          // viewer's hand card, keyed by card.id
    case discardCard(Int)                       // a card in the current `lastPlay` fan, keyed by card.id
    case opponentSlot(seat: Int, index: Int)    // a face-down hand fan's slot
    case stock
}

/// A card travelling between two anchors in the game view's top overlay layer (SPEC §5.3).
struct YanivFlyingCard: Identifiable {
    let id: Int
    let card: YanivCard
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
}

/// The stock badge's shimmer while `.stockReshuffled` moves the buried discard history back into it.
struct YanivStockEffect: Equatable {
    var glow: Double = 0
}

/// The dimmed tag a seat's plate shows once its score has crossed 200 (SPEC §0); the plate stays visible in the
/// fixed opponent layout rather than being removed.
struct YanivEliminatedBadge: View {
    var body: some View {
        Text("Eliminated", comment: "Yaniv badge on an opponent's plate once their score has crossed 200 and they're out of the game")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.white.opacity(0.12)))
    }
}
