//
//  EuchreHandResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// What the hand-results panel shows (SPEC §5.4): how the hand ended, who named trump, and each team's tricks, points and new total, the viewer's team first.
struct EuchreHandResultsContent: Identifiable, Equatable {
    struct Team: Identifiable, Equatable {
        let id: Int             // team index relative to the viewer: drives colour and glyph
        let label: String
        let tricksText: String  // "Tricks: 3"
        let points: Int
        let totalText: String   // "Total: 7"
    }

    let id: Int
    let headline: String        // "Made it", "March!", "Alone march!" or "Euchred!"
    let detail: String          // "Left Opponent: Trump Spades"
    let teams: [Team]
}

/// The panel that follows a scored hand. It takes the tap and only ever advances; under VoiceOver it waits for "Next".
struct EuchreHandResultsOverlay: View {
    let content: EuchreHandResultsContent
    let waitsForNext: Bool
    let onAdvance: () -> Void

    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(verbatim: content.headline)
                    .font(.title2.weight(.heavy))
                Text(verbatim: content.detail)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .accessibilityElement(children: .combine)
            .accessibilityFocused($focused)

            ForEach(content.teams) { team in
                Divider().overlay(Color.white.opacity(0.2))
                teamBlock(team)
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Euchre hand-results panel button (shown with VoiceOver) that moves on to the next hand")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture { onAdvance() }
        .accessibilityElement(children: .contain)
        .onAppear { if waitsForNext { focused = true } }
        .onChange(of: content.id) { _, _ in if waitsForNext { focused = true } }
    }

    private func teamBlock(_ team: EuchreHandResultsContent.Team) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: team.id))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: team.id))
                    .accessibilityHidden(true)
                Text(verbatim: team.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(verbatim: team.points > 0 ? "+\(team.points)" : "\(team.points)")
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
            }
            .font(.headline.weight(.bold))

            HStack {
                Text(verbatim: team.tricksText)
                Spacer(minLength: 4)
                Text(verbatim: team.totalText)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.75))
        }
        .accessibilityElement(children: .combine)
    }
}
