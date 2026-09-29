//
//  WhotCardFaceView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Draws a `WhotCard`'s face programmatically — no raster art (SPEC §5, §7.3): a rounded-rect background, the suit
/// glyph large and centered, or a "WHOT" wordmark for a wild card, plus the number mirrored into two opposite
/// corners (like a real card's corner indices) except a Whot card, which just shows its number once, small.
///
/// This is a deliberate v1 placeholder look (SPEC §7.3 leaves the permanent style to a HUMAN decision), but it's the
/// actual rendering path, not a stand-in image: Whot has no raster front at all, unlike every other game here.
struct WhotCardFaceView: View {
    let card: WhotCard
    var cardHeight: CGFloat = 150

    private var cardWidth: CGFloat { cardHeight * 0.7 }

    private var accent: Color { Self.accentColor(for: card.suit) }

    /// Shared with `WhotSuitPickerView` so its buttons match each suit's card-face color.
    static func accentColor(for suit: WhotSuit?) -> Color {
        switch suit {
        case .circle:   return Color(red: 0.82, green: 0.2, blue: 0.22)
        case .triangle: return Color(red: 0.2, green: 0.46, blue: 0.85)
        case .cross:    return Color(red: 0.16, green: 0.58, blue: 0.32)
        case .square:   return Color(red: 0.55, green: 0.35, blue: 0.78)
        case .star:     return Color(red: 0.86, green: 0.56, blue: 0.1)
        case nil:       return .black
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cardHeight * 0.08, style: .continuous)
                .fill(Color.white)
            RoundedRectangle(cornerRadius: cardHeight * 0.08, style: .continuous)
                .stroke(accent.opacity(0.4), lineWidth: max(1, cardHeight * 0.012))

            if card.isWhot {
                VStack(spacing: cardHeight * 0.03) {
                    Text(verbatim: "WHOT")
                        .font(.system(size: cardHeight * 0.15, weight: .black, design: .rounded))
                        .foregroundStyle(.black)
                    Text(verbatim: "\(card.number)")
                        .font(.system(size: cardHeight * 0.09, weight: .semibold, design: .rounded))
                        .foregroundStyle(.black.opacity(0.7))
                }
            } else {
                Image(systemName: card.suit!.sfSymbolName)
                    .font(.system(size: cardHeight * 0.34))
                    .foregroundStyle(accent)

                VStack {
                    HStack {
                        corner
                        Spacer()
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        corner.rotationEffect(.degrees(180))
                    }
                }
                .padding(cardHeight * 0.07)
            }
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: cardHeight * 0.08, style: .continuous))
    }

    private var corner: some View {
        Text(verbatim: "\(card.number)")
            .font(.system(size: cardHeight * 0.1, weight: .bold, design: .rounded))
            .foregroundStyle(accent)
    }
}
