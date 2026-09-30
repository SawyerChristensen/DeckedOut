//
//  YanivResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// What the round-results panel shows (SPEC §5.4): one row per seat active entering the round, the viewer first.
struct YanivResultsContent: Identifiable, Equatable {
    struct Row: Identifiable, Equatable {
        let id: Int             // seat relative to the viewer: drives colour and glyph
        let label: String
        let handCaption: String // "Hand: 5"
        let delta: Int          // what the round added to the seat's running score
        let total: Int
        let tag: String?        // "+30 Asaf" and/or "Eliminated", joined; nil if neither applies
    }

    let id: Int
    let rows: [Row]
}

/// The panel that follows a scored round. It takes the tap and only ever advances; under VoiceOver it waits for "Next".
struct YanivResultsOverlay: View {
    let content: YanivResultsContent
    let waitsForNext: Bool
    let onAdvance: () -> Void

    @AccessibilityFocusState private var focusedRow: Int?

    var body: some View {
        VStack(spacing: 10) {
            ForEach(content.rows) { row in
                rowView(row)
                    .accessibilityFocused($focusedRow, equals: row.id)
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Yaniv round-results panel button (shown with VoiceOver) that moves on to the next round")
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
        .onAppear { if waitsForNext { focusedRow = content.rows.first?.id } }
        .onChange(of: content.id) { _, _ in if waitsForNext { focusedRow = content.rows.first?.id } }
    }

    private func rowView(_ row: YanivResultsContent.Row) -> some View {
        HStack(spacing: 8) {
            Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: row.id))
                .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: row.id))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(verbatim: row.label)
                        .font(.headline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let tag = row.tag {
                        Text(verbatim: tag)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.winYellow)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                Text(verbatim: row.handCaption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            Text(verbatim: row.delta > 0 ? "+\(row.delta)" : "\(row.delta)")
                .font(.title3.weight(.heavy))
                .monospacedDigit()
            Text(verbatim: "\(row.total)")
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
