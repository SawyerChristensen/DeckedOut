//
//  YanivResultsOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// What the round-results panel shows (SPEC §5.4): who called, then one row per seat that was still in the round,
/// the viewer first.
struct YanivResultsContent: Identifiable, Equatable {
    struct Row: Identifiable, Equatable {
        let id: Int             // seat relative to the viewer: drives colour and glyph
        let label: String
        let handCaption: String // "Hand: 5"
        let deltaText: String   // what the round added to the seat's running score: "+12", "0"
        let total: Int
        let tags: [String]      // "+30 Asaf", "Halved", "Eliminated": whichever apply
        let spoken: String      // the whole row in words, for VoiceOver
    }

    let id: Int
    let result: YanivRoundResult // what the panel shows: the manager hears it once the panel has had its time
    let headline: String        // "Left Opponent called Yaniv!"
    let subheadline: String?    // why the caller is charged, when the call failed
    let note: String?           // to the caller who won: nothing is sent until the next round's first discard
    let rows: [Row]

    /// How long the panel stays up by itself: long enough to read a row per seat.
    var dwell: Double { 2.2 + 0.7 * Double(rows.count) + (note == nil ? 0 : 1.5) }
}

/// The panel that follows a scored round. It takes the tap and only ever advances; under VoiceOver it waits for "Next".
struct YanivResultsOverlay: View {
    let content: YanivResultsContent
    let waitsForNext: Bool
    let isModal: Bool // VoiceOver stays in the panel while it is up; not under a notice, which is modal itself
    let onAdvance: () -> Void

    @AccessibilityFocusState private var isHeadlineFocused: Bool

    var body: some View {
        ViewThatFits(in: .vertical) {
            panel
            panel.dynamicTypeSize(...DynamicTypeSize.xxxLarge) // five seats at the largest text, under four of them
            panel.dynamicTypeSize(...DynamicTypeSize.xLarge) // and on a short phone
        }
        .frame(maxWidth: 340)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isModal ? .isModal : [])
        .accessibilityAction(.escape) { onAdvance() }
        .onAppear { if waitsForNext { isHeadlineFocused = true } }
        .onChange(of: content.id) { _, _ in if waitsForNext { isHeadlineFocused = true } }
    }

    private var panel: some View {
        VStack(spacing: 10) {
            VStack(spacing: 2) {
                Text(verbatim: content.headline)
                    .font(.title3.weight(.heavy))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let subheadline = content.subheadline {
                    Text(verbatim: (LayoutDirection.ofAppLanguage == .rightToLeft ? "\u{200F}" : "") + subheadline) // in Arabic it starts with "Asaf!" in Latin letters, and would run left to right
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($isHeadlineFocused)
            Divider().overlay(Color.white.opacity(0.2))

            ForEach(content.rows) { row in
                YanivResultsRow(row: row)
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
                    Text("Next", comment: "Yaniv round-results panel button (shown with VoiceOver) that moves on to the next round")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                        .padding(.vertical, 4) // reaches 44 pt for a finger; taken back below, so nothing moves
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -4)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, .ofAppLanguage) // opened over a table, which is laid out left to right in every language; the result is read
        .contentShape(Rectangle())
        .onTapGesture { onAdvance() }
    }
}

/// One seat's line in the panel: who, what their hand held and what was made of it, the points and the new total.
/// The numbers are always whole; the words wrap, and at the accessibility sizes they get the panel's width to do it in.
private struct YanivResultsRow: View {
    let row: YanivResultsContent.Row

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        glyph
                        name
                    }
                    HStack(spacing: 8) {
                        details
                            .frame(maxWidth: .infinity, alignment: .leading)
                        numbers
                    }
                }
            } else {
                HStack(spacing: 8) {
                    glyph
                    VStack(alignment: .leading, spacing: 1) {
                        name
                        details
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    numbers
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.spoken))
    }

    private var glyph: some View {
        Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: row.id))
            .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: row.id))
    }

    private var name: some View {
        Text(verbatim: row.label)
            .font(.headline.weight(.bold))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The hand's worth and its tags on one line where they fit, the tags on a line of their own where they don't.
    private var details: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                handCaption
                tags
            }
            VStack(alignment: .leading, spacing: 1) {
                handCaption
                HStack(spacing: 6) { tags }
            }
            VStack(alignment: .leading, spacing: 1) {
                handCaption
                tags
            }
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var handCaption: some View {
        Text(verbatim: row.handCaption)
            .foregroundStyle(.white.opacity(0.7))
    }

    private var tags: some View {
        ForEach(row.tags, id: \.self) { tag in
            Text(verbatim: tag)
                .foregroundStyle(Color.winYellow)
        }
    }

    private var numbers: some View {
        HStack(spacing: 8) {
            Text(verbatim: row.deltaText)
                .font(.title3.weight(.heavy))
            Text(verbatim: row.total.formatted())
                .font(.headline.weight(.bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: 40, alignment: .trailing)
        }
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }
}
