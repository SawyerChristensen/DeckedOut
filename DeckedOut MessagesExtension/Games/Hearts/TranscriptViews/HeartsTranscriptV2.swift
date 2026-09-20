//
//  HeartsTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct HeartsTranscriptV2: View {
    let gameState: HeartsV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: HeartsTable { gameState.table }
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

    private var winMessage: String {
        playerWon ? "I won in Hearts!" : "You won in Hearts!"
    }

    /// "You 34 · Low 21", or "Low 21" alone for a watcher without a seat.
    private var scoreLine: String {
        let low = table.scores.min() ?? 0
        guard let seat = viewerSeat, table.scores.indices.contains(seat) else {
            return String(localized: "Low \(low)", comment: "Hearts transcript score line for a watcher. The %lld is the lowest score at the table")
        }
        return String(localized: "You \(table.scores[seat]) · Low \(low)", comment: "Hearts transcript score line. The first %lld is the viewer's total, the second is the lowest total at the table")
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
                        if let seat = viewerSeat, table.hands.indices.contains(seat) {
                            HeartsTranscriptPlayerHand(cards: HeartsTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                    }

                Text(scoreLine)
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(.white)
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? winMessage : "Your turn in Hearts!")
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Hearts", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Hearts", comment: "VoiceOver accessibility label for the Hearts game transcript bubble"))
        .accessibilityInputLabels([
            Text("Hearts", comment: "Voice Control input label – Hearts game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Hearts game", comment: "Voice Control input label – Hearts game transcript bubble"),
            Text("Hearts card game", comment: "Voice Control input label – Hearts game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
