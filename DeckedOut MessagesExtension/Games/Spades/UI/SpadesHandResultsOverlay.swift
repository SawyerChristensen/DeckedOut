//
//  SpadesHandResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// What the hand-results panel shows (SPEC §5.4): each team's bid, tricks and how those turned into points, the viewer's team first.
struct SpadesHandResultsContent: Identifiable, Equatable {
    struct Team: Identifiable, Equatable {
        let id: Int             // team index relative to the viewer: drives colour and glyph
        let label: String
        let headline: String    // "Bid 5 · Took 6"
        let lines: [String]     // contract, bags, nil and sandbag-penalty lines
        let handTotal: Int
        let bagsText: String
    }

    let id: Int
    let teams: [Team]
}

/// The panel that follows a scored hand. It takes the tap and only ever advances; under VoiceOver it waits for "Next".
struct SpadesHandResultsOverlay: View {
    let content: SpadesHandResultsContent
    let waitsForNext: Bool
    let onAdvance: () -> Void

    @AccessibilityFocusState private var focusedTeam: Int?

    var body: some View {
        VStack(spacing: 12) {
            ForEach(content.teams) { team in
                teamBlock(team)
                    .accessibilityFocused($focusedTeam, equals: team.id)
                if team.id != content.teams.last?.id {
                    Divider().overlay(Color.white.opacity(0.2))
                }
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Spades hand-results panel button (shown with VoiceOver) that moves on to the next hand")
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
        .onAppear { if waitsForNext { focusedTeam = 0 } }
        .onChange(of: content.id) { _, _ in if waitsForNext { focusedTeam = 0 } }
    }

    private func teamBlock(_ team: SpadesHandResultsContent.Team) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: team.id))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: team.id))
                    .accessibilityHidden(true)
                Text(verbatim: team.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(verbatim: team.handTotal > 0 ? "+\(team.handTotal)" : "\(team.handTotal)")
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(team.handTotal < 0 ? Color.lossRed : .white)
            }
            .font(.headline.weight(.bold))

            Text(verbatim: team.headline)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))

            VStack(spacing: 2) {
                ForEach(team.lines, id: \.self) { line in
                    Text(verbatim: line)
                }
            }
            .font(.subheadline.weight(.medium))

            Text(verbatim: team.bagsText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.65))
        }
        .accessibilityElement(children: .combine)
    }
}
