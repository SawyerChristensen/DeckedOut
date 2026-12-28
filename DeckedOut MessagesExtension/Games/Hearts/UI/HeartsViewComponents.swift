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
    case scoreLane(seat: Int)                   // the scoreboard marker a won trick sweeps to
}

/// The four seats' colours and glyphs, counted clockwise from the viewer (0 = the viewer). Nobody is partnered, so every seat gets its own.
enum HeartsSeatStyle {
    /// Under the white of the points a seat takes, which nobody wants: `lossRed` is too light to carry white, and too close to the felt to be read on it.
    static let pointsRed = Color(red: 0.78, green: 0.1, blue: 0.13)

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

/// The end of the game for someone in the chat who had no seat in it: who won and the four totals, with no trophy
/// and no loss mark, since a watcher neither won nor lost.
struct HeartsFinalStandingsView: View {
    let headline: String?
    let lines: [String]

    var body: some View {
        VStack(spacing: 6) {
            Text("Game over!", comment: "Hearts banner over a finished game for someone watching without a seat")
                .font(.title2.weight(.heavy))
                .multilineTextAlignment(.center)
            if let headline {
                Text(verbatim: headline)
                    .font(.headline)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineLimit(2) //a long seat name wraps before it shrinks: the total is at the line's end
                        .minimumScaleFactor(0.6)
                }
            }
            .padding(.top, 4)
        }
        .foregroundStyle(.white)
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
