//
//  CribbageShowOverlay.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// One hand or crib being counted in the show.
struct CribbageShowContent: Identifiable, Equatable {
    let id: Int            // the step's id
    let title: String
    let relativeTeam: Int
    let cards: [Card]
    let backName: String?  // themes the fronts to the deck they belong to; nil = the local player's
    let starter: Card
    let starterBackName: String?
    let lines: [String]
    let total: Int
}

/// The show breakdown panel (SPEC §5.6). Sits over the empty hand and lower table so the score board stays visible.
struct CribbageShowOverlay: View {
    let content: CribbageShowContent
    let waitsForNext: Bool //under VoiceOver the panel waits for "Next" instead of moving on by itself (SPEC A18)
    let onAdvance: () -> Void

    @AccessibilityFocusState private var titleIsFocused: Bool

    private let cardHeight: CGFloat = 76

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
            .font(.headline.weight(.bold))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleIsFocused)

            HStack(alignment: .bottom, spacing: 14) {
                HStack(spacing: -cardHeight * 0.3) {
                    ForEach(Array(content.cards.enumerated()), id: \.element.id) { index, card in
                        CardView(frontImage: card.imageName, backImageName: content.backName, cardHeight: cardHeight)
                            .frame(width: cardHeight * 0.7, height: cardHeight)
                            .shadow(color: .black.opacity(0.25), radius: 3)
                            .modifier(CribbageDealEntrance(index: index))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: content.cards.map(CribbageManager.cardName).joined(separator: ", ")))

                VStack(spacing: 3) {
                    CardView(frontImage: content.starter.imageName, backImageName: content.starterBackName, cardHeight: cardHeight)
                        .frame(width: cardHeight * 0.7, height: cardHeight)
                        .shadow(color: .black.opacity(0.25), radius: 3)
                    Text("Starter", comment: "Cribbage show panel label under the starter card (the card cut from the deck, which counts with every hand)")
                        .font(.caption2.weight(.semibold))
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
            .font(.subheadline.weight(.medium))

            Text(verbatim: CribbageManager.totalText(content.total))
                .font(.title3.weight(.heavy))
                .monospacedDigit()

            if waitsForNext {
                Button(action: onAdvance) {
                    Text("Next", comment: "Cribbage show panel button (shown with VoiceOver) that moves on to the next hand being counted")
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
        .onTapGesture { onAdvance() } //the panel takes the tap; it only ever advances, never skips (SPEC A17)
        .accessibilityElement(children: .contain)
        .onAppear { if waitsForNext { titleIsFocused = true } }
        .onChange(of: content.id) { _, _ in if waitsForNext { titleIsFocused = true } }
    }
}
