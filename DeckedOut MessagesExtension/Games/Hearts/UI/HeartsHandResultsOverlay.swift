//
//  HeartsHandResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// What the hand-results panel shows (SPEC §5.4): one row per seat, the viewer first, with a headline when someone shot the moon.
struct HeartsHandResultsContent: Identifiable, Equatable {
    struct Row: Identifiable, Equatable {
        let id: Int             // seat relative to the viewer: drives colour and glyph
        let label: String
        let taken: String       // "12 points"
        let delta: Int          // what the hand added to the seat's running score
        let total: Int
    }

    let id: Int
    let headline: String?       // "You shot the moon!" when someone did
    let subheadline: String?    // "Everyone else +26"
    let rows: [Row]
}

/// The panel that follows a scored hand. It takes the tap and only ever advances; under VoiceOver it waits for "Next".
struct HeartsHandResultsOverlay: View {
    let content: HeartsHandResultsContent
    let waitsForNext: Bool
    let onAdvance: () -> Void

    @AccessibilityFocusState private var focusedRow: Int?

    var body: some View {
        VStack(spacing: 10) {
            if let headline = content.headline {
                VStack(spacing: 2) {
                    Text(verbatim: headline)
                        .font(.title3.weight(.heavy))
                        .multilineTextAlignment(.center)
                    if let subheadline = content.subheadline {
                        Text(verbatim: subheadline)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Divider().overlay(Color.white.opacity(0.2))
            }

            ForEach(content.rows) { row in
                rowView(row)
                    .accessibilityFocused($focusedRow, equals: row.id)
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Hearts hand-results panel button (shown with VoiceOver) that moves on to the next hand")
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

    private func rowView(_ row: HeartsHandResultsContent.Row) -> some View {
        HStack(spacing: 8) {
            Image(systemName: HeartsSeatStyle.glyph(forRelativeSeat: row.id))
                .foregroundStyle(HeartsSeatStyle.color(forRelativeSeat: row.id))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: row.label)
                    .font(.headline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(verbatim: row.taken)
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
