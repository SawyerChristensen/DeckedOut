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

    /// The cards someone watching sees, worked out once: finding the last trick plays the message's turns again.
    private let watchedCards: [Card]

    init(gameState: SpadesV2GameState, localParticipantID: UUID, onHeightChange: ((CGFloat) -> Void)? = nil) {
        self.gameState = gameState
        self.localParticipantID = localParticipantID
        self.onHeightChange = onHeightChange
        self.watchedCards = gameState.seats.contains(localParticipantID) ? [] : Self.cardsOnTable(in: gameState)
    }

    private var table: SpadesTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.team(ofSeat: seat) == table.winningTeam
    }

    /// The trick in the order it was played, or the one just taken until the next is led. Empty before a hand's first card.
    private static func cardsOnTable(in gameState: SpadesV2GameState) -> [Card] {
        let table = gameState.table
        guard table.phase == .playing else { return [] }
        func played(_ trick: [Card?], from leader: Int) -> [Card] { (0..<4).compactMap { trick[(leader + $0) % 4] } }
        let trick = played(table.currentTrick, from: table.trickLeader)
        guard trick.isEmpty, table.tricksWon.contains(where: { $0 > 0 }), let turn = gameState.replayedTurns().last else { return trick }
        for step in turn.steps.reversed() {
            if case .trickWon(_, let cards) = step.event, cards.count == 4 { return played(cards, from: turn.start.trickLeader) }
        }
        return []
    }

    /// "Your Team 210 · Opponents 180", or for a watcher the two partnerships by number, "Team 1: 210 · Team 2: 180",
    /// with a colon to keep that number and the score apart.
    private var scoreLine: String {
        let myTeam = (viewerSeat ?? 0) % 2
        let mine = table.scores[myTeam], theirs = table.scores[1 - myTeam]
        if viewerSeat == nil {
            return (0..<2).map { SpadesManager.labeled(SpadesManager.teamName($0), table.scores[$0].formatted()) }.joined(separator: " · ")
        }
        return String(localized: "Your Team \(mine) · Opponents \(theirs)", comment: "Spades transcript score line. The first %lld is the viewer's team score, the second is the opponents' score")
    }

    /// What the bubble says under the table. Four players and any number of watchers read the same message, so it
    /// is worded for whoever is looking: a winner, the player whose turn it is, a player waiting on a seat named by
    /// its place at their table ("waiting for opponent" would be wrong with a partner among the other three), or
    /// someone with no seat at all. For everyone who didn't win, the finished game is simply over.
    private var caption: String {
        if gameOver {
            return playerWon
                ? String(localized: "I won in Spades!", comment: "Spades template win caption/summary")
                : String(localized: "Game over!", comment: "Template caption/summary of the message that ends a group game the sender didn't win")
        }
        guard viewerSeat != nil else {
            return String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
        }
        return SpadesManager.waitingStatus(for: table, viewerSeat: viewerSeat)
            ?? String(localized: "Your turn in Spades!", comment: "Spades template message caption")
    }

    /// The viewer's own hand; for a watcher, the cards everyone at the table can see. While the bids go round there are
    /// none, and what is always so stands there: spades are trump.
    @ViewBuilder
    private func felt(width: CGFloat) -> some View {
        if let seat = viewerSeat {
            SpadesTranscriptPlayerHand(cards: SpadesTranscriptPlayerHand.contents(of: table, seat: seat), availableWidth: width)
        } else if !watchedCards.isEmpty {
            SpadesTranscriptPlayerHand(cards: watchedCards, availableWidth: width)
        } else {
            Image(systemName: "suit.spade.fill")
                .font(.system(size: 56))
                .foregroundStyle(.black)
                .frame(width: 100, height: 100)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.15), radius: 10)
        }
    }

    /// The bubble for VoiceOver: whose move it is, or who won, and the scores.
    private var spokenSummary: String {
        var parts = [caption]
        if gameOver, !playerWon, let winner = table.winningTeam { parts.append(SpadesManager.winnerText(forTeam: winner, viewerSeat: viewerSeat)) }
        parts.append(scoreLine)
        return parts.formatted(.list(type: .and, width: .narrow))
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                // The trophy or the loss mark for a player; someone who only watched neither won nor lost, and gets the flag.
                SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon)
                scoreText
            } else {
                // The score sits above the hand, as the invite's count does: a fan of thirteen reaches lower than
                // its area and tucks behind the caption, where under it the score would be white on white cards.
                VStack(spacing: 0) {
                    scoreText
                        .padding(.top, 10)
                    Color.clear
                        .frame(height: 146)
                        .overlay { //keeps a wide fan from widening the bubble
                            GeometryReader { proxy in
                                felt(width: proxy.size.width)
                                    .position(x: proxy.size.width / 2, y: 72)
                            }
                        }
                        .clipped()
                }
            }

            CaptionTextView(isWaiting: false, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
        }
        .fixedSize(horizontal: false, vertical: true) //every line at its full height whatever the bubble's height is so far: the height reported below is the one it is then given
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
        .accessibilityLabel(Text("Spades game", comment: "VoiceOver accessibility label for the Spades game transcript bubble: the game, not the suit"))
        .accessibilityValue(Text(verbatim: spokenSummary)) //VoiceOver reads the whole bubble as one element
        .accessibilityInputLabels([
            Text(verbatim: SpadesManager.gameName),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Spades game", comment: "Voice Control input label – Spades game transcript bubble"),
            Text("Spades card game", comment: "Voice Control input label – Spades game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }

    /// Both scores on one line where they fit, otherwise a line for each team.
    private var scoreText: some View {
        SpadesWholeLine(text: scoreLine, wrapped: scoreLine.replacingOccurrences(of: " · ", with: "\n"), style: .subheadline, smallerStyle: .footnote, design: .serif)
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.3)))
            .padding(.horizontal, 8)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) //one bubble's width: past this a team's name and score no longer fit it
    }
}
