//
//  WhotCardFaceView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Draws a `WhotCard`'s face in code, with no raster art: a white card, the shape large in the middle (or the
/// "WHOT" wordmark for a wild card), and in two opposite corners an index of the number over the shape (a "W" for a
/// wild card). The index is what a fanned hand shows of a covered card, so it carries the shape and not only its
/// colour.
///
/// The look is a placeholder until the game has painted faces, but it is the real drawing path, not a stand-in
/// image: Whot has no raster front at all, unlike every other game here.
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
            CardOutline()
                .fill(Color.white)
            CardOutline()
                .stroke(accent.opacity(0.4), lineWidth: max(1, cardHeight * 0.012))

            if let suit = card.suit {
                Image(systemName: suit.sfSymbolName)
                    .font(.system(size: cardHeight * 0.34))
                    .foregroundStyle(accent)
            } else {
                Text(verbatim: "WHOT")
                    .font(.system(size: cardHeight * 0.15, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
            }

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
            .padding(.horizontal, cardHeight * 0.04)
            .padding(.vertical, cardHeight * 0.035)
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(CardOutline())
        .environment(\.layoutDirection, .leftToRight) // a card's index is at its top left in every language, in the bubble as on the table
    }

    /// The number over the shape, narrow enough to show in the strip a fanned card leaves of the one under it.
    private var corner: some View {
        VStack(spacing: -cardHeight * 0.01) {
            Text(verbatim: "\(card.number)")
                .font(.system(size: cardHeight * 0.115, weight: .bold, design: .rounded))
            if let suit = card.suit {
                Image(systemName: suit.sfSymbolName)
                    .font(.system(size: cardHeight * 0.07, weight: .bold))
            } else {
                Text(verbatim: "W")
                    .font(.system(size: cardHeight * 0.085, weight: .black, design: .rounded))
            }
        }
        .foregroundStyle(accent)
        .fixedSize()
    }
}
