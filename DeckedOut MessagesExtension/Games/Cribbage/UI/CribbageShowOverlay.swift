//
//  CribbageShowOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// One hand or crib being counted in the show.
struct CribbageShowContent: Identifiable, Equatable {
    let id: Int            // names the hand and whose cards were counted
    let title: String
    let relativeTeam: Int
    let cards: [Card]
    let starter: Card
    let lines: [String]
    let total: Int
}

/// The show breakdown panel (SPEC §5.6). Sits over the empty hand and lower table so the score board stays visible.
struct CribbageShowOverlay: View {
    let content: CribbageShowContent
    let cardHeight: CGFloat
    let waitsForNext: Bool //under VoiceOver the panel waits for "Next" instead of moving on by itself (SPEC A18)
    let onAdvance: () -> Void
    var onSkip: (() -> Void)? = nil //the panel covers the utility row's Skip, so it carries one of its own (SPEC A17)

    @AccessibilityFocusState private var titleIsFocused: Bool

    private let tapMargin: CGFloat = 9 //what the buttons take beyond what is drawn, on each side, for a target of 44 points

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: content.relativeTeam))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: content.relativeTeam))
                    .accessibilityHidden(true)
                Text(verbatim: content.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.title3.weight(.bold))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleIsFocused)

            HStack(alignment: .top, spacing: 12) { //the starter level with the hand it counts with, its caption under it
                HStack(spacing: -cardHeight * 0.7 * 0.67) { //a third of each covered card shows, its whole corner
                    ForEach(Array(content.cards.enumerated()), id: \.element.id) { index, card in
                        CardView(frontImage: card.imageName, cardHeight: cardHeight) //the viewer's deck, whosever hand it is: these are read for their suits
                            .frame(width: cardHeight * 0.7, height: cardHeight)
                            .shadow(color: .black.opacity(0.25), radius: 3)
                            .modifier(CribbageDealEntrance(index: index))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: content.cards.map(CribbageManager.cardName).joined(separator: ", ")))

                VStack(spacing: 3) {
                    CardView(frontImage: content.starter.imageName, cardHeight: cardHeight)
                        .frame(width: cardHeight * 0.7, height: cardHeight)
                        .shadow(color: .black.opacity(0.25), radius: 3)
                    Text("Starter", comment: "Cribbage show panel label under the starter card (the card cut from the deck, which counts with every hand)")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: CribbageManager.starterLabel(content.starter)))
            }

            VStack(spacing: 2) {
                if content.lines.isEmpty {
                    Text("No points", comment: "Cribbage show panel when a hand or crib scores nothing")
                } else {
                    ForEach(content.lines, id: \.self) { line in
                        Text(verbatim: line)
                    }
                }
            }
            .font(.body.weight(.medium))

            if onSkip == nil || waitsForNext {
                totalRow(showsSkipWord: false)
            } else {
                // The word where there is room for it beside the total (both differ a lot between languages), else the symbol alone.
                ViewThatFits(in: .horizontal) {
                    totalRow(showsSkipWord: true)
                    totalRow(showsSkipWord: false)
                }
            }

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Cribbage show panel button (shown with VoiceOver) that moves on to the next hand being counted")
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.2)))
                        .padding(tapMargin)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-tapMargin)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: 380)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .onTapGesture { onAdvance() } //the panel takes the tap; it only ever advances, never skips (SPEC A17)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal) //the table under it is out of VoiceOver's reach, as it is out of a finger's
        .onAppear { if waitsForNext { titleIsFocused = true } }
        .onChange(of: content.id) { _, _ in if waitsForNext { titleIsFocused = true } }
    }

    /// The total, with Skip at the row's end. A hidden twin of the button at the other end keeps the total centred.
    private func totalRow(showsSkipWord: Bool) -> some View {
        HStack(spacing: 8) {
            if let onSkip {
                skipButton(onSkip, showsWord: showsSkipWord)
                    .hidden()
                    .accessibilityHidden(true)
            }
            Text(verbatim: CribbageManager.totalText(content.total))
                .font(.title2.weight(.heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
            if let onSkip {
                skipButton(onSkip, showsWord: showsSkipWord)
            }
        }
    }

    private func skipButton(_ action: @escaping () -> Void, showsWord: Bool) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if showsWord {
                    Text("Skip", comment: "Cribbage button that skips the rest of the animations")
                        .lineLimit(1)
                }
                Image(systemName: "forward.end.fill")
            }
            .font(.headline)
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.black.opacity(0.35)))
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin)
        .accessibilityLabel(Text("Skip", comment: "Cribbage button that skips the rest of the animations"))
        .accessibilityHint(Text("Skips to the end of the animations.", comment: "VoiceOver hint for the Cribbage Skip button"))
    }
}
