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

    /// The cards someone watching sees, worked out once: finding the last trick plays the message's turns again.
    private let watchedCards: [Card]

    init(gameState: HeartsV2GameState, localParticipantID: UUID, onHeightChange: ((CGFloat) -> Void)? = nil) {
        self.gameState = gameState
        self.localParticipantID = localParticipantID
        self.onHeightChange = onHeightChange
        self.watchedCards = gameState.seats.contains(localParticipantID) ? [] : Self.cardsOnTable(in: gameState)
    }

    private var table: HeartsTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.winningSeat == seat
    }

    /// What the bubble says under the table. Four people and any number of watchers read the same message, so it is
    /// worded for whoever is looking: the winner, the player whose turn it is, a player waiting on a named seat,
    /// or someone with no seat at all.
    private var caption: String {
        if gameOver {
            return playerWon
                ? String(localized: "I won in Hearts!", comment: "Hearts template win caption/summary")
                : String(localized: "Game over!", comment: "Caption under a finished game's bubble for everyone who didn't win it")
        }
        guard let seat = viewerSeat else {
            return String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
        }
        if table.actor == seat {
            return String(localized: "Your turn in Hearts!", comment: "Hearts template message caption")
        }
        return HeartsManager.waitingStatus(for: table, seenFrom: seat) ?? ""
    }

    /// "You 34 · Low 21", or "Low 21" alone for a watcher without a seat.
    private var scoreLine: String {
        let low = table.scores.min() ?? 0
        guard let seat = viewerSeat, table.scores.indices.contains(seat) else {
            return String(localized: "Low \(low)", comment: "Hearts transcript score line for a watcher. The %lld is the lowest score at the table")
        }
        return String(localized: "You \(table.scores[seat]) · Low \(low)", comment: "Hearts transcript score line. The first %lld is the viewer's total, the second is the lowest total at the table")
    }

    /// The viewer's own hand; for a watcher, the cards everyone at the table can see.
    private var shownCards: [Card] {
        viewerSeat.map { HeartsTranscriptPlayerHand.contents(of: table, seat: $0) } ?? watchedCards
    }

    /// The trick in the order it was played, or the one just taken until the next is led. Empty before a hand's first card.
    private static func cardsOnTable(in gameState: HeartsV2GameState) -> [Card] {
        let table = gameState.table
        guard table.phase == .playing else { return [] }
        func played(_ trick: [Card?], from leader: Int) -> [Card] { (0..<4).compactMap { trick[(leader + $0) % 4] } }
        let trick = played(table.currentTrick, from: table.trickLeader)
        guard trick.isEmpty, table.trickNumber > 0, let turn = gameState.replayedTurns().last else { return trick }
        for step in turn.steps.reversed() {
            if case .trickWon(_, let cards, _) = step.event, cards.count == 4 { return played(cards, from: turn.start.trickLeader) }
        }
        return []
    }

    /// While the cards are being passed there is nothing on the table a watcher could see: the four totals stand there instead.
    private var showsTotals: Bool { viewerSeat == nil && watchedCards.isEmpty }

    /// Every seat and its total, as the score board names them: "Player 1: 24".
    private var totals: [String] {
        table.scores.indices.map { HeartsManager.labeled(HeartsManager.seatName($0, seenFrom: viewerSeat), table.scores[$0].formatted()) }
    }

    private var totalsView: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(totals.enumerated()), id: \.offset) { seat, line in
                HStack(spacing: 8) {
                    Image(systemName: HeartsSeatStyle.glyph(forRelativeSeat: seat)) //a watcher's table is seen from seat 0
                        .font(.footnote)
                        .foregroundStyle(HeartsSeatStyle.color(forRelativeSeat: seat))
                    Text(verbatim: line)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .font(.system(.subheadline, design: .serif, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.3)))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The bubble for VoiceOver: whose move it is, or who won, and how the scores stand.
    private var spokenSummary: String {
        var parts = [caption]
        if gameOver {
            if !playerWon, let winner = HeartsManager.winnerHeadline(of: table, seenFrom: viewerSeat) { parts.append(winner) }
            parts += totals
        } else if viewerSeat == nil {
            parts += totals
        } else {
            parts.append(scoreLine)
        }
        return HeartsManager.listed(parts)
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon) //a watcher neither won nor lost: the flag, as in every table game

            } else if showsTotals {
                totalsView
                    .padding(.horizontal, 8)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 180)

            } else {
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        GeometryReader { proxy in
                            HeartsTranscriptPlayerHand(cards: shownCards, availableWidth: proxy.size.width)
                                .position(x: proxy.size.width / 2, y: proxy.size.height / 2 + 6)
                        }
                    }

                Text(scoreLine)
                    .font(.system(.subheadline, design: .serif, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1) //one line of the bubble's width: past this the lowest score, at its end, would be cut off
                    .padding(.horizontal, 10)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.45))) //the ends of a full fan reach down here: the line stays readable over them
                    .padding(.horizontal, 8)
            }

            CaptionTextView(isWaiting: false, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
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
        .accessibilityLabel(Text("Hearts game", comment: "VoiceOver accessibility label for the Hearts game transcript bubble: the game, not the suit"))
        .accessibilityValue(Text(verbatim: spokenSummary))
        .accessibilityInputLabels([
            Text(verbatim: HeartsManager.gameName),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Hearts game", comment: "Voice Control input label – Hearts game transcript bubble"),
            Text("Hearts card game", comment: "Voice Control input label – Hearts game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
