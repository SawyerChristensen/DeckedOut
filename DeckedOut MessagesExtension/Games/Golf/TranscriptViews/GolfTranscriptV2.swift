//
//  GolfTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 4/15/26.
//

import SwiftUI

struct GolfTranscriptV2: View {
    let gameState: GolfV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var mySeatIndex: Int? { gameState.seats.firstIndex(of: localParticipantID) }
    private var playersHand: [Card] {
        guard let idx = mySeatIndex, idx < gameState.hands.count else { return [] }
        return gameState.hands[idx]
    }
    private var isMyTurn: Bool {
        guard let idx = mySeatIndex else { return false }
        return gameState.currentSeatIndex == idx
    }

    /// Whoever moved last sent the message.
    private var senderSeat: Int { (gameState.currentSeatIndex - 1 + gameState.seats.count) % gameState.seats.count }

    private var playerFaceUpIndices: Set<Int> {
        guard let idx = mySeatIndex, idx < gameState.faceUpIndices.count else { return [] }
        var faceUp = gameState.faceUpIndices[idx]
        if idx == senderSeat, let replacedIdx = gameState.lastPlayerIndexReplaced {
            faceUp.insert(replacedIdx)
        }
        return faceUp
    }

    private var isLastRound: Bool {
        gameState.goingOutSeat != nil && !gameOver
    }

    private var gameOver: Bool {
        guard let goSeat = gameState.goingOutSeat else { return false }
        return gameState.currentSeatIndex == goSeat
    }

    private var playerWon: Bool { mySeatIndex.map(hasWon) ?? false }

    /// Whoever went out has to beat everyone else; a tie goes to the others.
    private func hasWon(_ seat: Int) -> Bool {
        let scores = gameState.hands.map { GolfManager.calculateScore(hand: $0) }
        guard gameOver, scores.indices.contains(seat) else { return false }
        let bestOtherScore = scores.enumerated().filter { $0.offset != seat }.map(\.element).min() ?? Int.max
        return seat == gameState.goingOutSeat ? scores[seat] < bestOtherScore : scores[seat] <= bestOtherScore
    }

    /// In the sender's voice, whoever is looking, as the message's own caption is. A sender who lost can only tell the
    /// other of two players that they won.
    private var gameOverMessage: String {
        if hasWon(senderSeat) { return "I won in Golf!" }
        return mySeatIndex != nil && gameState.seats.count == 2 ? "You won in Golf!" : "Game over!"
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                GameOverTranscriptView(playerWon: playerWon)

            } else if playersHand != [] {
                GolfTranscriptPlayerHand(cards: playersHand, faceUpIndices: playerFaceUpIndices)
                    .offset(y: 6)
                    .frame(height: 150)
            } else { //should never trigger
                Color.clear
                    .frame(height: 150)
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? gameOverMessage : (isLastRound ? "Last turn in Golf!" : "Your turn in Golf!"), isFinalOverride: gameOver)
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Golf", sessionID: gameState.sessionID)
                GameCenterManager.shared.reportWin(firstWin: .firstWinGolf)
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
        .accessibilityLabel(Text("Golf", comment: "VoiceOver accessibility label for the Golf game transcript bubble"))
        .accessibilityInputLabels([
            Text("Golf", comment: "Voice Control input label – Golf game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Golf game", comment: "Voice Control input label – Golf game transcript bubble"),
            Text("Golf card game", comment: "Voice Control input label – Golf game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
