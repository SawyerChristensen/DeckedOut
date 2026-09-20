//
//  EuchreTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct EuchreTranscriptV2: View {
    let gameState: EuchreV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: EuchreTable { gameState.table }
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
        playerWon ? "I won in Euchre!" : "You won in Euchre!"
    }

    /// "Your Team 7 · Opponents 4", or the two partnerships by number for a watcher.
    private var scoreLine: String {
        let myTeam = (viewerSeat ?? 0) % 2
        let mine = table.scores[myTeam], theirs = table.scores[1 - myTeam]
        if viewerSeat == nil {
            return String(localized: "Team \(myTeam + 1) \(mine) · Team \(2 - myTeam) \(theirs)", comment: "Euchre transcript score line for a watcher. The first %lld is a team number, then its score, then the other team's number and score")
        }
        return String(localized: "Your Team \(mine) · Opponents \(theirs)", comment: "Euchre transcript score line. The first %lld is the viewer's team score, the second is the opponents' score")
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
                        if let seat = viewerSeat, table.hands.indices.contains(seat), table.sitOut != seat { //a sitting-out viewer has no cards to play
                            EuchreTranscriptPlayerHand(cards: EuchreTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                    }

                HStack(spacing: 6) {
                    Text(scoreLine)
                    if let trump = table.trump { //named trump rides next to the score
                        Image(systemName: trump.sfSymbolName)
                            .foregroundStyle(trump == .hearts || trump == .diamonds ? Color.lossRed : Color.black)
                            .padding(4)
                            .background(Circle().fill(.white))
                    }
                }
                .font(.system(.subheadline, design: .serif, weight: .semibold))
                .foregroundStyle(.white)
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? winMessage : "Your turn in Euchre!")
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Euchre", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Euchre", comment: "VoiceOver accessibility label for the Euchre game transcript bubble"))
        .accessibilityInputLabels([
            Text("Euchre", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Euchre game", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Euchre card game", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
