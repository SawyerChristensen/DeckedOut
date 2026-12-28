//
//  SpadesViewComponents.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// Where the game view looks up a card's or marker's position (SPEC §5.3). Anchors are `CribbageCardAnchor`s in the
/// `CribbageSpace` coordinate space, reported through `reportsCribbageAnchor`.
enum SpadesFrameSlot: Hashable {
    case playerCard(Int)                        // keyed by card.id, so sorting never retargets a flight
    case opponentSlot(seat: Int, index: Int)    // a face-down fan's slot
    case trickSlot(seat: Int)                   // where that seat's card lies in the trick
    case teamLane(relativeTeam: Int)            // the scoreboard marker a won trick sweeps to
}

enum SpadesStyle {
    /// Under the white of points lost: `lossRed` is too light to carry white, and too close to the felt to be read on it.
    static let lossCapsule = Color(red: 0.78, green: 0.1, blue: 0.13)
}

/// A line that has to be read to its end (which opponent it is, the second team's score): on one line where that
/// fits, one text style smaller if that is all it takes, otherwise wrapped at its full size. Never cut.
struct SpadesWholeLine: View {
    let text: String
    var wrapped: String? = nil // where it breaks, if anywhere but between two words won't do
    let style: Font.TextStyle
    let smallerStyle: Font.TextStyle
    var design: Font.Design = .default

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: text)
                .font(.system(style, design: design, weight: .semibold))
                .lineLimit(1)
            Text(verbatim: text)
                .font(.system(smallerStyle, design: design, weight: .semibold))
                .lineLimit(1)
            Text(verbatim: wrapped ?? text)
                .font(.system(style, design: design, weight: .semibold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5) //only for a single word wider than the place it has, or a row's fixed height
        }
    }
}

/// The end of the game for someone in the chat who had no seat in it: who won and both scores, with no trophy and no
/// loss mark, since a watcher neither won nor lost.
struct SpadesFinalScoresView: View {
    let headline: String?
    let lines: [String]

    var body: some View {
        VStack(spacing: 6) {
            Text("Game over!", comment: "Banner over a finished game for someone watching without a seat")
                .font(.title2.weight(.heavy))
            if let headline {
                Text(verbatim: headline)
                    .font(.headline)
            }
            VStack(spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .padding(.top, 4)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, .ofAppLanguage) //read, not part of the table's diagram
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }
}

/// A card travelling between two anchors in the top overlay layer.
struct SpadesFlyingCard: Identifiable {
    let id: Int
    let card: Card
    let backName: String? // nil = the local player's own deck
    var center: CGPoint
    var angle: Angle
    var height: CGFloat
    var flip: Double      // 0 face up, 180 face down
    var opacity: Double = 1
}
