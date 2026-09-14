//
//  CribbageTranscriptLegacy.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

struct CribbageTranscriptLegacy: View {
    let gameState: CribbageGameState
    let isFromMe: Bool
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: CribbageTable { gameState.table }
    private var viewerSeat: Int { isFromMe ? gameState.senderSeat : 1 - gameState.senderSeat }
    private var gameOver: Bool { table.phase == .gameOver }
    private var playerWon: Bool { gameOver && table.winningTeam == viewerSeat }

    /// Captions are written in the sender's voice, matching the template caption the sender's device chose.
    private var winMessage: String {
        table.winningTeam == gameState.senderSeat ? "I won in Cribbage!" : "You won in Cribbage!"
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {

            if gameOver {
                GameOverTranscriptView(playerWon: playerWon)

            } else {
                let hand = CribbageTranscriptPlayerHand.contents(of: table, seat: viewerSeat)
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        CribbageTranscriptPlayerHand(cards: hand.cards, dimmedCardIDs: hand.dimmed)
                            .offset(y: 6)
                    }
            }

            CaptionTextView(isWaiting: isFromMe, altText: gameOver ? winMessage : "Your turn in Cribbage!")

        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Cribbage", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Cribbage", comment: "VoiceOver accessibility label for the Cribbage game transcript bubble"))
        .accessibilityInputLabels([
            Text("Cribbage", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Cribbage game", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Cribbage card game", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
