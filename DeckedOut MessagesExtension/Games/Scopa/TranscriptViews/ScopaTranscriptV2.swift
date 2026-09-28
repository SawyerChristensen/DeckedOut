//
//  ScopaTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

struct ScopaTranscriptV2: View {
    let gameState: ScopaV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: ScopaTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.team(of: seat) == table.winningTeam
    }

    private var winMessage: String {
        playerWon ? "I won in Scopa!" : "You won in Scopa!"
    }

    /// "Your Team 7 · Opponents 4" (four players), or "You 7 · Opponent 4" / "You 7 · Left Opponent 4 · Right Opponent 5":
    /// the viewer's side first, then clockwise. A watcher sees the teams or seats by number.
    private var scoreLine: String {
        let first = table.team(of: viewerSeat ?? 0)
        return (0..<table.teamCount)
            .map { offset -> String in
                let team = (first + offset) % table.teamCount
                let label = ScopaManager.teamLabel(team, playerCount: table.playerCount, viewerSeat: viewerSeat)
                return "\(label) \(table.scores[team])"
            }
            .joined(separator: " · ")
    }

    private static let tableCap = 8

    /// The face-up cards on the table, small, in arrival order.
    private var tableRow: some View {
        let shown = Array(table.tableCards.prefix(Self.tableCap))
        let overflow = table.tableCards.count - shown.count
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
        .frame(height: 60) //an empty table keeps the bubble the same height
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
                            ScopaTranscriptPlayerHand(cards: ScopaTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                    }

                tableRow

                Text(scoreLine)
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? winMessage : "Your turn in Scopa!")
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Scopa", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Scopa", comment: "VoiceOver accessibility label for the Scopa game transcript bubble"))
        .accessibilityInputLabels([
            Text("Scopa", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Scopa game", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Scopa card game", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
