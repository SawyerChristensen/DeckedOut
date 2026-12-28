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
    /// Two players: the caption bar's own "Waiting for opponent…" says it. With more, the caption names the seat.
    private var waitsOnTheOpponent: Bool {
        !gameOver && viewerSeat != nil && !isMyTurn && table.playerCount == 2
    }

    /// What the bubble says under the table. Up to four players and any number of watchers read the same message,
    /// so it is worded for whoever is looking: the winner, the one player who lost to them, the player whose turn
    /// it is, a player waiting on a named seat, or someone with no seat at all.
    private var caption: String {
        if gameOver {
            if playerWon {
                return String(localized: "I won in Scopa!", comment: "Scopa template win caption/summary")
            }
            if viewerSeat != nil, table.playerCount == 2 {
                return String(localized: "Your opponent won!", comment: "Win headline when the only other player won the game")
            }
            return String(localized: "Game over!", comment: "Caption under a finished game's bubble for everyone who didn't win it")
        }
        guard let seat = viewerSeat else {
            return String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
        }
        if table.actor == seat {
            return String(localized: "Your turn in Scopa!", comment: "Scopa template message caption")
        }
        return ScopaManager.waitingStatus(for: table, viewerSeat: seat) ?? ""
    }

    /// The teams in the order the score line names them: the viewer's side first, then clockwise.
    private var teamsInOrder: [Int] {
        let first = table.team(of: viewerSeat ?? 0)
        return (0..<table.teamCount).map { (first + $0) % table.teamCount }
    }

    /// "Your Team 7 · Opponents 4" (four players), or "You 7 · Opponent 4" / "You 7 · Left Opponent 4 · Right Opponent 5".
    private var scoreLine: String {
        teamsInOrder.map(labeledScore).joined(separator: " · ")
    }

    /// A watcher sees the teams or seats by number, so there a colon keeps that number and the score apart.
    private func labeledScore(ofTeam team: Int) -> String {
        let label = ScopaManager.teamLabel(team, playerCount: table.playerCount, viewerSeat: viewerSeat)
        return viewerSeat == nil ? ScopaManager.labeled(label, "\(table.scores[team])") : "\(label) \(table.scores[team])"
    }

    /// The same scores with each side's shape from the table in place of its name, for a bubble too narrow for the
    /// names. The viewer's own keeps its name as long as there is room for that one.
    private func shapesLine(namingViewer: Bool) -> Text {
        var line = Text(verbatim: "")
        for (offset, team) in teamsInOrder.enumerated() {
            if offset > 0 { line = line + Text(verbatim: "  ") }
            if offset == 0, namingViewer {
                line = line + Text(verbatim: labeledScore(ofTeam: team))
            } else {
                line = line + Text(Image(systemName: CribbageSeatStyle.glyph(forRelativeTeam: offset)))
                    .foregroundStyle(CribbageSeatStyle.color(forRelativeTeam: offset))
                line = line + Text(verbatim: " \(table.scores[team])")
            }
        }
        return line
    }

    /// What VoiceOver reads after the game's name: the caption, who won where the caption doesn't say, and the scores.
    private var spokenValue: String {
        var parts = [caption]
        if gameOver, !playerWon, let winner = table.winningTeam {
            parts.append(ScopaManager.winnerText(winner, playerCount: table.playerCount, viewerSeat: viewerSeat))
        }
        parts.append(contentsOf: ScopaManager.scoreLines(for: table, viewerSeat: viewerSeat))
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    /// Nothing lies on the table and the viewer holds nothing: the scores are all there is to show.
    private var hasNoCards: Bool {
        !gameOver && table.tableCards.isEmpty && viewerSeat.map { ScopaTranscriptPlayerHand.contents(of: table, seat: $0).isEmpty } ?? true
    }

    private static let tableCap = 8

    /// The band is as tall at every text size, so what is written on it stops growing here. (The caption under it
    /// doesn't, and VoiceOver reads the scores at any size.)
    private static let bandTextLimit = DynamicTypeSize.xxxLarge

    /// The face-up cards on the table, in arrival order: small above the viewer's hand, larger for a watcher. They
    /// close up as they grow in number, so the whole row and its count stay inside a bubble `width` wide.
    private func tableRow(cardHeight: CGFloat, width: CGFloat) -> some View {
        let shown = Array(table.tableCards.prefix(Self.tableCap))
        let overflow = table.tableCards.count - shown.count
        let cardWidth = cardHeight * 0.7
        let room = max(width - 24, cardWidth)
        let step = min(cardWidth * 0.67, (room - cardWidth) / CGFloat(max(shown.count - 1, 1)))
        return HStack(spacing: step - cardWidth) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, card in
                CardView(frontImage: card.imageName)
                    .frame(width: cardWidth, height: cardHeight)
                    .zIndex(Double(index))
                    .shadow(color: .black.opacity(0.15), radius: 4)
            }
        }
        .environment(\.layoutDirection, .leftToRight) // the row overlaps left to right so every card's corner shows; mirrored, each card would cover the next one's
        .overlay(alignment: .topTrailing) {
            if overflow > 0 {
                Text(verbatim: "+\(overflow)")
                    .font(.system(.subheadline, design: .serif, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.black.opacity(0.45)))
                    .dynamicTypeSize(...Self.bandTextLimit)
            }
        }
        .frame(height: cardHeight) //an empty table keeps its place
    }

    /// Every side's score, in the most words the bubble has room for: a score is never what is cut off.
    private var scoreCapsule: some View {
        let wordings = [Text(verbatim: scoreLine), shapesLine(namingViewer: true), shapesLine(namingViewer: false)]
        let styles: [Font.TextStyle] = [.subheadline, .footnote, .caption2]
        return ViewThatFits(in: .horizontal) {
            ForEach(0..<(wordings.count * styles.count), id: \.self) { choice in //one loop, not one inside another: ViewThatFits stops the app if two of its choices share an id
                wordings[choice / styles.count].font(.system(styles[choice % styles.count], design: .serif, weight: .semibold))
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .dynamicTypeSize(...Self.bandTextLimit)
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.black.opacity(0.7))) //it lies over the hand: the line stays readable on the cards
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }

    /// The band above the caption, the height of every other game's bubble: the table's cards along the top with
    /// the viewer's hand rising from behind the caption under them, or the result once the game is over.
    @ViewBuilder
    private var band: some View {
        if gameOver {
            SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon) //a watcher neither won nor lost: the flag
        } else {
            GeometryReader { proxy in //laid over the band, so a wide fan never widens the bubble
                ZStack(alignment: .top) {
                    if let seat = viewerSeat {
                        ScopaTranscriptPlayerHand(cards: ScopaTranscriptPlayerHand.contents(of: table, seat: seat))
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .offset(y: 52)
                        tableRow(cardHeight: 56, width: proxy.size.width)
                            .padding(.top, 8)
                    } else { //a watcher has no hand to show and sees the table in its place
                        tableRow(cardHeight: 86, width: proxy.size.width)
                            .frame(height: proxy.size.height)
                            .offset(y: -8)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            }
            .frame(height: 150)
        }
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            ZStack(alignment: hasNoCards ? .center : .bottom) {
                band
                scoreCapsule //over the foot of the band, where the hand's cards run down behind the caption
            }

            CaptionTextView(isWaiting: waitsOnTheOpponent, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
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
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityInputLabels([
            Text("Scopa", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Scopa game", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Scopa card game", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
