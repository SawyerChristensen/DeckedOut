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
    let result: HeartsHandResult // the scored hand the panel is for
    let headline: String?       // "You shot the moon!" when someone did
    let subheadline: String?    // "Everyone else +26"
    let note: String?           // why another hand follows a reached target: the lowest total is shared
    let rows: [Row]
}

/// The panel that follows a scored hand. It takes the tap and only ever advances; under VoiceOver it waits for "Next".
struct HeartsHandResultsOverlay: View {
    let content: HeartsHandResultsContent
    let waitsForNext: Bool
    let isModal: Bool // VoiceOver stays in the panel while it is up; not under a notice, which is modal itself
    let onAdvance: () -> Void

    @AccessibilityFocusState private var focusedRow: Int?

    var body: some View {
        VStack(spacing: 10) {
            if let headline = content.headline {
                VStack(spacing: 2) {
                    Text(verbatim: headline)
                        .font(.title3.weight(.heavy))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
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

            if let note = content.note {
                Text(verbatim: note)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.winYellow)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Hearts hand-results panel button (shown with VoiceOver) that moves on to the next hand")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                        .padding(.vertical, 4) //answers a tap over 44 pt; the padding is taken back outside
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -4)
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
        .environment(\.layoutDirection, .ofAppLanguage) //read, not part of the table's diagram
        .contentShape(Rectangle())
        .onTapGesture { onAdvance() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isModal ? .isModal : [])
        .accessibilityAction(.escape) { onAdvance() } //the two-finger scrub, as on the win screen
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
                    .lineLimit(row.label.contains(" ") ? 2 : 1) //a long name takes a second line before it gets smaller
                    .minimumScaleFactor(0.7)
                Text(verbatim: row.taken)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            Text(verbatim: row.delta.formatted(.number.sign(strategy: .always(includingZero: false))))
                .font(.title3.weight(.heavy))
                .monospacedDigit()
                .fixedSize() //the name gives way, never a number
            Text(verbatim: row.total.formatted())
                .font(.headline.weight(.bold))
                .monospacedDigit()
                .fixedSize()
                .foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}
