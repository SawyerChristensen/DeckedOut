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
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.team(ofSeat: seat) == table.winningTeam
    }
    private var senderWon: Bool { gameState.senderSeat.map { table.team(ofSeat: $0) == table.winningTeam } ?? false }

    /// Two players: the caption bar's own "Waiting for opponent…" says it. With more it may be a partner, and the
    /// caption names the seat.
    private var waitsOnTheOpponent: Bool {
        guard let seat = viewerSeat, let actor = table.actor else { return false }
        return actor != seat && table.playerCount == 2
    }

    /// What the bubble says under the table. While the game is on it is worded for whoever is looking. The ending is in
    /// the sender's voice, as the message's own caption is, so a loser can read "I won"; in a group a sender who lost
    /// can't say "you won", since most of the people reading it didn't.
    private var caption: String {
        if gameOver {
            if senderWon { return String(localized: "I won in Cribbage!", comment: "Cribbage template win caption/summary") }
            return gameState.isHeadToHead
                ? String(localized: "You won in Cribbage!", comment: "Cribbage template win caption/summary")
                : String(localized: "Game over!", comment: "Caption under a finished game's bubble when the group player who sent it didn't win")
        }
        guard let seat = viewerSeat else {
            return String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
        }
        return CribbageManager.waitingStatus(for: table, seenFrom: seat)
            ?? String(localized: "Your turn in Cribbage!", comment: "Cribbage template message caption")
    }

    /// Every side's score with its name, the viewer's first, as on the table's board.
    private var scores: [String] {
        let first = table.team(ofSeat: viewerSeat ?? 0)
        return (0..<table.teamCount).map { relative in
            let team = (first + relative) % table.teamCount
            return CribbageManager.labeled(CribbageManager.laneLabel(forTeam: team, in: table, seenFrom: viewerSeat), table.scores[team].formatted())
        }
    }

    /// What VoiceOver reads after the game's name: the caption, whose turn it is for someone watching, and the scores.
    private var spokenValue: String {
        let turn = viewerSeat == nil ? CribbageManager.waitingStatus(for: table, seenFrom: nil) : nil
        return ([caption] + (turn.map { [$0] } ?? []) + scores).joined(separator: ", ")
    }

    // MARK: - What someone watching sees

    /// The felt is as tall at every text size, so what is written on it stops growing here.
    private static let feltTextLimit = DynamicTypeSize.xxxLarge

    /// Someone with no seat has no hand to show. They get what lies in the middle of the table, the starter and the
    /// cards on the count, over the scores; and the scores alone while the crib is still being filled.
    @ViewBuilder
    private var watchedTable: some View {
        if let starter = table.starter {
            VStack(spacing: 10) {
                GeometryReader { proxy in middleCards(starter: starter, width: proxy.size.width) }
                    .frame(height: 90)
                scoreCapsule
            }
            .padding(.top, 6)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(scores.enumerated()), id: \.offset) { team, score in
                    HStack(spacing: 8) {
                        Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: team))
                            .imageScale(.small)
                            .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: team))
                        Text(verbatim: score)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
            }
            .font(.system(.title3, design: .serif, weight: .semibold))
            .foregroundStyle(.white)
            .dynamicTypeSize(...Self.feltTextLimit)
            .padding(.horizontal, 12)
        }
    }

    /// The starter, and set apart from it the cards of the count in the order they were laid. These close up as they
    /// grow in number, so that all of them stay inside a bubble `width` wide.
    private func middleCards(starter: Card, width: CGFloat) -> some View {
        let cardHeight: CGFloat = 90, cardWidth = cardHeight * 0.7, gap: CGFloat = 14
        let count = table.countCards
        let room = width - 24 - cardWidth - gap
        let step = min(cardWidth * 0.55, max(room - cardWidth, 0) / CGFloat(max(count.count - 1, 1)))
        return HStack(spacing: gap) {
            middleCard(starter, height: cardHeight)
            if !count.isEmpty {
                HStack(spacing: step - cardWidth) {
                    ForEach(count) { middleCard($0, height: cardHeight) }
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight) // mirrored, each card would cover the corner index of the one before it
        .frame(width: width, height: cardHeight)
    }

    private func middleCard(_ card: Card, height: CGFloat) -> some View {
        CardView(frontImage: card.imageName, cardHeight: height)
            .frame(width: height * 0.7, height: height)
            .background { CardShadow(cardHeight: height, isInBubble: true) }
    }

    /// The scores on one line, in the largest type the bubble has room for.
    private var scoreCapsule: some View {
        let styles: [Font.TextStyle] = [.subheadline, .footnote, .caption2]
        return ViewThatFits(in: .horizontal) {
            ForEach(styles.indices, id: \.self) { choice in
                Text(verbatim: scores.joined(separator: " · "))
                    .font(.system(styles[choice], design: .serif, weight: .semibold))
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .dynamicTypeSize(...Self.feltTextLimit)
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .padding(.horizontal, 8)
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon) //a watcher neither won nor lost: the flag, as in every table game

            } else if let seat = viewerSeat {
                let hand = CribbageTranscriptPlayerHand.contents(of: table, seat: seat)
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        CribbageTranscriptPlayerHand(cards: hand.cards, dimmedCardIDs: hand.dimmed, isTheirTurn: table.actor == seat)
                            .offset(y: 40) //its foot is behind the caption
                    }
            } else { //watching without a seat
                Color.clear
                    .frame(height: 150)
                    .overlay { watchedTable }
            }

            CaptionTextView(isWaiting: waitsOnTheOpponent, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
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
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityInputLabels([
            Text("Cribbage", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Cribbage game", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Cribbage card game", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
