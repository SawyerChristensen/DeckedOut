//
//  SpadesTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct SpadesTranscriptV2: View {
    let gameState: SpadesV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: SpadesTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.team(ofSeat: seat) == table.winningTeam
    }

    private var winMessage: String {
        playerWon ? "I won in Spades!" : "You won in Spades!"
    }

    /// "Your Team 210 · Opponents 180", or the two partnerships by number for a watcher.
    private var scoreLine: String {
        let myTeam = (viewerSeat ?? 0) % 2
        let mine = table.scores[myTeam], theirs = table.scores[1 - myTeam]
        if viewerSeat == nil {
            return String(localized: "Team \(myTeam + 1) \(mine) · Team \(2 - myTeam) \(theirs)", comment: "Spades transcript score line for a watcher. The first %lld is a team number, then its score, then the other team's number and score")
        }
        return String(localized: "Your Team \(mine) · Opponents \(theirs)", comment: "Spades transcript score line. The first %lld is the viewer's team score, the second is the opponents' score")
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
                            SpadesTranscriptPlayerHand(cards: SpadesTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                    }

                Text(scoreLine)
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(.white)
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? winMessage : "Your turn in Spades!")
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Spades", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Spades", comment: "VoiceOver accessibility label for the Spades game transcript bubble"))
        .accessibilityInputLabels([
            Text("Spades", comment: "Voice Control input label – Spades game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Spades game", comment: "Voice Control input label – Spades game transcript bubble"),
            Text("Spades card game", comment: "Voice Control input label – Spades game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
