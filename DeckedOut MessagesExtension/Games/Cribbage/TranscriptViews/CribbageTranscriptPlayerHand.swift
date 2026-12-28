//
//  CribbageTranscriptPlayerHand.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// The viewer's cards in a transcript bubble: face up, with already-played cards dimmed. On their turn a hand of four
/// turns over now and then to spell that out, "YOUR" and then "TURN", and back (SPEC A24).
struct CribbageTranscriptPlayerHand: View {
    let cards: [Card]
    var dimmedCardIDs: Set<Int> = []
    var isTheirTurn = false

    /// How many times the hand has turned over.
    @State private var turns = 0
    /// Whether the cards have moved apart, for the letters on their backs to be read.
    @State private var isSpread = false

    /// Whether the cards are in the bubble yet.
    @State private var isDealt = false

    // Constants tuned for the small iMessage bubble
    private let cardWidth: CGFloat = 84 //120 * 0.7
    private let cardHeight: CGFloat = 120
    private var spacing: CGFloat {
        let baseSpacing: CGFloat = isSpread ? -30 : -55
        guard cards.count > 5 else { return baseSpacing }
        return baseSpacing - CGFloat(cards.count - 5) * 2.0
    }
    private let fanningAngle: Double = 5.0

    /// What the hand spells, a letter a card and a page each time it turns over, before it's the cards again.
    private var words: [String] { isTheirTurn && cards.count == 4 ? DeckInviteChant.yourTurn : [] }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                let multiplier = Double(index) - Double(cards.count - 1) / 2.0
                let lean = multiplier * fanningAngle

                turningCard(card, at: index)
                    .frame(width: cardWidth, height: cardHeight)
                    .background { CardShadow(cardHeight: cardHeight, turn: rotation, lean: lean, isInBubble: true) }
                    .zIndex(Double(index))
                    .rotationEffect(.degrees(lean))
                    .offset(y: CGFloat(abs(multiplier * 5.0)))
                    .animation(
                        .spring(response: 0.6, dampingFraction: 0.7)
                        .delay(Double(index) * 0.2),
                        value: turns
                    )
                    .dealtIn(isDealt, index: index, count: cards.count, fromMiddle: multiplier * (cardWidth + spacing), lean: lean)
            }
        }
        .offset(y: isSpread ? -10 : 0)
        .animation(.spring(response: 0.8, dampingFraction: 1), value: isSpread)
        .environment(\.layoutDirection, .leftToRight) // a fan is not text: mirrored, each card would cover the corner index of the one before it
        .task {
            do {
                try await TranscriptDeal.deal($isDealt, count: cards.count)
                try await spellWords()
            } catch {} //the bubble is gone
        }
    }

    // MARK: - Turning over

    /// Goes on for as long as the bubble is up. In the time Crazy 8s' and Gin's hands take: the cards turn over and then
    /// move apart, and close up again before they turn back.
    private func spellWords() async throws {
        guard !words.isEmpty else { return }
        while true {
            try await Task.sleep(for: .seconds(5))
            turns += 1
            try await Task.sleep(for: .seconds(1.2))
            isSpread = true
            for _ in words.dropFirst() {
                try await Task.sleep(for: .seconds(2.5))
                turns += 1
            }
            try await Task.sleep(for: .seconds(2.5))
            isSpread = false
            try await Task.sleep(for: .seconds(0.4))
            turns += 1
        }
    }

    private var rotation: Double { Double(turns) * 180 }

    /// Which page is up after `turns` turns: 0 is the cards themselves, and the words follow.
    private func page(after turns: Int) -> Int { (turns + words.count + 1) % (words.count + 1) }

    /// The side that's up has the page the hand is at. The other still has the one before, which it shows until it's edge-on.
    private func turningCard(_ card: Card, at index: Int) -> some View {
        let frontIsUp = turns.isMultiple(of: 2)
        return ZStack {
            side(of: card, at: index, page: page(after: frontIsUp ? turns - 1 : turns))
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .modifier(FlipOpacity(rotation: rotation + 180))
            side(of: card, at: index, page: page(after: frontIsUp ? turns : turns - 1))
                .modifier(FlipOpacity(rotation: rotation))
        }
        .rotation3DEffect(.degrees(rotation), axis: (x: 0, y: 1, z: 0))
    }

    private func side(of card: Card, at index: Int, page: Int) -> some View {
        Group {
            if page == 0 {
                CardView(frontImage: card.imageName, cardHeight: cardHeight)
                    .brightness(dimmedCardIDs.contains(card.id) ? -0.3 : 0)
            } else {
                LetterCardImage(character: letter(at: index, of: words[page - 1]))
            }
        }
        .animation(nil, value: turns) //a side gets its new page while it's turned away, all at once
    }

    private func letter(at index: Int, of word: String) -> String {
        let letters = Array(word)
        // A Hebrew word starts on the rightmost card.
        let place = DeckInviteChant.direction(of: [word]) == .rightToLeft ? cards.count - 1 - index : index
        return letters.indices.contains(place) ? String(letters[place]) : " "
    }

    /// What a seat's transcript hand shows: the cards still held while discarding, or the kept four during the play with the played ones dimmed.
    static func contents(of table: CribbageTable, seat: Int) -> (cards: [Card], dimmed: Set<Int>) {
        guard table.hands.indices.contains(seat) else { return ([], []) }
        if table.phase == .discarding || table.keptHands[seat].isEmpty {
            return (table.hands[seat], [])
        }
        return (table.keptHands[seat], Set(table.playedCards[seat].map(\.id)))
    }
}
