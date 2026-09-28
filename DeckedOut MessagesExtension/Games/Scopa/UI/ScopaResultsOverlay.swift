//
//  ScopaResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// What the round-results panel shows (SPEC §5.4): one column per team, the viewer's first, one row per way to score.
struct ScopaResultsContent: Identifiable, Equatable {
    struct Cell: Equatable {
        let text: String
        let earnedPoint: Bool
    }

    struct Team: Identifiable, Equatable {
        let id: Int             // team index relative to the viewer: drives colour and glyph
        let label: String
        let cells: [Cell]       // in `ScopaResultsContent.rowLabels` order
        let total: Int
        let spoken: String      // the whole column as one VoiceOver sentence
    }

    let id: Int
    let teams: [Team]

    static var rowLabels: [String] {
        [String(localized: "Cards", comment: "Scopa round results row: how many cards each team captured; the team with the most scores a point"),
         String(localized: "Coins", comment: "Scopa round results row: how many diamonds (coins) each team captured; the team with the most scores a point"),
         String(localized: "Seven of coins", comment: "Scopa round results row: which team captured the seven of diamonds, worth a point"),
         String(localized: "Primiera", comment: "Scopa round results row: each team's primiera sum (best card of every suit); the highest scores a point"),
         String(localized: "Scopas", comment: "Scopa round results row: how many times each team cleared the table, a point each")]
    }
}

/// The panel that follows a scored round. It takes the tap and only ever advances; under VoiceOver it waits for "Next".
struct ScopaResultsOverlay: View {
    let content: ScopaResultsContent
    let waitsForNext: Bool
    let onAdvance: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 26
    @AccessibilityFocusState private var focusedTeam: Int?

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 6) {
                labelColumn
                ForEach(content.teams) { team in
                    teamColumn(team)
                        .accessibilityFocused($focusedTeam, equals: team.id)
                }
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Scopa round-results panel button (shown with VoiceOver) that moves on to the next round")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .frame(maxWidth: 360)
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
        .onAppear { if waitsForNext { focusedTeam = content.teams.first?.id } }
        .onChange(of: content.id) { _, _ in if waitsForNext { focusedTeam = content.teams.first?.id } }
    }

    private var labelColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: rowHeight)
            ForEach(ScopaResultsContent.rowLabels, id: \.self) { label in
                Text(verbatim: label)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(height: rowHeight, alignment: .leading)
            }
            Color.clear.frame(height: rowHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true) //each team column reads its own rows
    }

    private func teamColumn(_ team: ScopaResultsContent.Team) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: team.id))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: team.id))
                Text(verbatim: team.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.footnote.weight(.bold))
            .frame(height: rowHeight)

            ForEach(Array(team.cells.enumerated()), id: \.offset) { _, cell in
                Text(verbatim: cell.text)
                    .font(.subheadline.weight(cell.earnedPoint ? .heavy : .regular))
                    .monospacedDigit()
                    .foregroundStyle(cell.earnedPoint ? Color.winYellow : .white.opacity(0.7))
                    .frame(height: rowHeight)
            }

            Text(verbatim: team.total > 0 ? "+\(team.total)" : "\(team.total)")
                .font(.title3.weight(.heavy))
                .monospacedDigit()
                .frame(height: rowHeight)
        }
        .frame(minWidth: 64)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: team.spoken))
    }
}
