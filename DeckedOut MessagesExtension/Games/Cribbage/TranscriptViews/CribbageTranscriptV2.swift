//
//  CribbageTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

struct CribbageTranscriptV2: View {
    let gameState: CribbageV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: CribbageTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat, table.hands.indices.contains(seat) else { return false }
        return table.team(ofSeat: seat) == table.winningTeam
    }

    /// In the sender's voice, whoever is looking, as the message's own caption is. In a group a sender who lost can't say
    /// "you won", since most of the people reading it didn't.
    private var gameOverMessage: String {
        let senderWon = gameState.lastActorSeat.map { table.team(ofSeat: $0) == table.winningTeam } ?? false
        return senderWon ? "I won in Cribbage!" : "Game over!"
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                GameOverTranscriptView(playerWon: playerWon)

            } else if let seat = viewerSeat, table.hands.indices.contains(seat) {
                let hand = CribbageTranscriptPlayerHand.contents(of: table, seat: seat)
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        CribbageTranscriptPlayerHand(cards: hand.cards, dimmedCardIDs: hand.dimmed, isTheirTurn: isMyTurn)
                            .offset(y: 50) //its foot is behind the caption
                    }
            } else { //watching without a seat
                Color.clear
                    .frame(height: 150)
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? gameOverMessage : "Your turn in Cribbage!", isFinalOverride: gameOver)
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
