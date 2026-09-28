//
//  IdiotTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

struct IdiotTranscriptV2: View {
    let gameState: IdiotV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: IdiotTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    /// The last player with cards. Everyone else who sat down has won (the game's win tracking counts them all).
    private var viewerIsTheIdiot: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.idiotSeat == seat
    }
    private var playerWon: Bool {
        guard gameOver, viewerSeat != nil else { return false }
        return !viewerIsTheIdiot
    }

    private var gameOverCaption: String {
        if viewerIsTheIdiot { return String(localized: "You're the Idiot!", comment: "Idiot win screen message when the local player finished last and is the Idiot") }
        return playerWon ? "I won in Idiot!" : "You won in Idiot!"
    }

    /// "Pile 6 · Draw 12": what's left to play on and to draw.
    private var pileLine: String {
        String(localized: "Pile \(table.pile.count) · Draw \(table.stock.count)", comment: "Idiot transcript line under the hand. The first %lld is how many cards are in the discard pile, the second how many are left in the face-down draw pile")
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
                            IdiotTranscriptPlayerHand(cards: IdiotTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                    }

                if table.phase == .playing {
                    HStack(spacing: 10) {
                        if let top = table.pile.last {
                            CardView(frontImage: top.imageName)
                                .frame(width: 42, height: 60)
                                .shadow(color: .black.opacity(0.15), radius: 4)
                        }
                        Text(pileLine)
                            .font(.system(.subheadline, design: .serif, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? gameOverCaption : "Your turn in Idiot!", altTextIsLocalized: viewerIsTheIdiot, isFinalOverride: gameOver ? true : nil)
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Idiot", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Idiot", comment: "VoiceOver accessibility label for the Idiot game transcript bubble"))
        .accessibilityInputLabels([
            Text("Idiot", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Idiot game", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Idiot card game", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
