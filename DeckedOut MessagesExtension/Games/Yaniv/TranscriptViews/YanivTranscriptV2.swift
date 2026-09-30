//
//  YanivTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

struct YanivTranscriptV2: View {
    let gameState: YanivV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: YanivTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.winningSeat == seat
    }

    /// The winner (if any) gets the trophy caption, everyone else "You won"; the rare no-winner edge case (every
    /// remaining seat eliminated in the same round) reuses the win screen's neutral headline instead.
    private var gameOverCaption: String {
        guard table.winningSeat != nil else {
            return String(localized: "The game has ended", comment: "Yaniv win screen headline for the rare case where every remaining seat is eliminated in the same round and nobody wins")
        }
        return playerWon ? "I won in Yaniv!" : "You won in Yaniv!"
    }

    /// "You 4 · Opponent 9" (two players), or a name per seat for 3-5: the viewer's own seat first, then clockwise.
    /// A watcher sees every seat by number.
    private var scoreLine: String {
        let first = viewerSeat ?? 0
        return (0..<table.playerCount)
            .map { offset -> String in
                let seat = (first + offset) % table.playerCount
                let label = YanivManager.seatName(seat, playerCount: table.playerCount, viewerSeat: viewerSeat)
                return "\(label) \(table.scores[seat])"
            }
            .joined(separator: " · ")
    }

    private static let lastPlayCap = 8

    /// The most recent discard, small, in play order.
    private var lastPlayRow: some View {
        let cards = table.lastPlay
        let shown = Array(cards.prefix(Self.lastPlayCap))
        let overflow = cards.count - shown.count
        return HStack(spacing: -14) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, card in
                CardView(frontImage: card.imageName)
                    .frame(width: 42, height: 60)
                    .zIndex(Double(index))
                    .shadow(color: .black.opacity(0.15), radius: 4)
            }
        }
        .overlay(alignment: .topTrailing) {
            if overflow > 0 {
                Text(verbatim: "+\(overflow)")
                    .font(.system(.subheadline, design: .serif, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.black.opacity(0.45)))
                    .zIndex(100)
            }
        }
        .frame(height: 60) //keeps the bubble the same height even with a single-card play
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                GameOverTranscriptView(playerWon: playerWon)

            } else {
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        if let seat = viewerSeat {
                            YanivTranscriptPlayerHand(cards: YanivTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                    }

                lastPlayRow

                Text(scoreLine)
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? gameOverCaption : "Your turn in Yaniv!")
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Yaniv", sessionID: gameState.sessionID)
            }
        }
        .background( //for measuring & reporting the view height
            GeometryReader { geometry in
                Color.clear
                    .onAppear {
                        onHeightChange?(geometry.size.height)
                    }
                    .onChange(of: geometry.size.height) { _, newHeight in
                        onHeightChange?(newHeight)
                    }
            }
        )
        .background(FeltBackgroundView())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text("Yaniv", comment: "VoiceOver accessibility label for the Yaniv game transcript bubble"))
        .accessibilityInputLabels([
            Text("Yaniv", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Yaniv game", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Yaniv card game", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
