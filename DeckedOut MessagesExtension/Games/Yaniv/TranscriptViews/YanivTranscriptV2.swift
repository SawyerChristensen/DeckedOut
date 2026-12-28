//
//  YanivTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

struct YanivTranscriptV2: View {
    let gameState: YanivV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: YanivTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.winningSeat == seat
    }
    /// Seated, and out of a game that is still going.
    private var isEliminated: Bool {
        guard !gameOver, let seat = viewerSeat, table.activeSeats.indices.contains(seat) else { return false }
        return !table.activeSeats[seat]
    }

    /// What the bubble says under the table. Up to five players and any number of watchers read the same message,
    /// so it is worded for whoever is looking: the winner, the one player they beat head to head, everyone else
    /// once it is over, the player whose turn it is, a player who is out, a player waiting on a named seat, or
    /// someone with no seat at all. Nil while the one other player is being waited on, which has its own caption.
    private var caption: String? {
        if gameOver {
            if playerWon { return String(localized: "I won in Yaniv!", comment: "Yaniv template win caption/summary") }
            // Head to head it was the opponent; in a group it is one of several, and there may be no winner at all.
            return gameState.isHeadToHead && table.winningSeat != nil
                ? String(localized: "Your opponent won!", comment: "Win headline when the only other player won the game")
                : YanivManager.gameOverText
        }
        guard let seat = viewerSeat else { return YanivManager.watchingText }
        if isEliminated { return YanivManager.eliminatedText }
        if table.actor == seat { return String(localized: "Your turn in Yaniv!", comment: "Yaniv template message caption") }
        return gameState.isHeadToHead ? nil : YanivManager.waitingStatus(for: table, seenFrom: seat)
    }

    /// The seats in the order the game view shows them: the viewer's own first, then clockwise. Someone watching
    /// sees them from seat 0.
    private var seatOrder: [Int] {
        let first = viewerSeat ?? 0
        return (0..<table.playerCount).map { (first + $0) % table.playerCount }
    }

    /// "Left Opponent called Yaniv!" when the turn this message carries ended a round by a call.
    private var callLine: String? {
        gameState.roundCaller.map { YanivManager.callHeadline(callerSeat: $0, playerCount: table.playerCount, viewerSeat: viewerSeat) }
    }

    /// The viewer's own hand; for someone with no cards (watching, or out of the game) the play on the pile, which
    /// everyone can see.
    private var shownCards: [YanivCard] {
        if let seat = viewerSeat, !isEliminated { return YanivTranscriptPlayerHand.contents(of: table, seat: seat) }
        return table.lastPlay
    }

    /// The play on the pile, small, as it lies: what the next player may take from.
    private var lastPlayRow: some View {
        HStack(spacing: -14) {
            ForEach(Array(table.lastPlay.enumerated()), id: \.element.id) { index, card in
                CardView(frontImage: card.imageName)
                    .frame(width: 42, height: 60)
                    .zIndex(Double(index))
                    .shadow(color: .black.opacity(0.15), radius: 4)
            }
        }
        .frame(height: 60) //keeps the bubble the same height even with a single-card play
        .environment(\.layoutDirection, .leftToRight) // the play lies on the table from its first card to its last, as the game view shows it; mirrored, each card would cover the next one's corner
    }

    /// Every seat's running score. Two players read "You 4 · Opponent 9"; from three seats up the names would not
    /// fit one line, so each seat is its colour and glyph from the table, with the viewer's own marked "You".
    @ViewBuilder
    private var scores: some View {
        if table.playerCount == 2 {
            Text(verbatim: seatOrder.map { "\(seatName($0)) \(score($0).formatted())" }.joined(separator: " · "))
                .font(.system(.subheadline, design: .serif, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        } else {
            ViewThatFits(in: .horizontal) {
                chipRow(seatOrder)
                VStack(spacing: 4) {
                    chipRow(Array(seatOrder.prefix(3)))
                    chipRow(Array(seatOrder.dropFirst(3)))
                }
            }
        }
    }

    private func chipRow(_ seats: [Int]) -> some View {
        HStack(spacing: 6) {
            ForEach(seats, id: \.self) { seat in
                chip(seat)
            }
        }
    }

    private func chip(_ seat: Int) -> some View {
        let relative = YanivManager.relativeSeat(of: seat, playerCount: table.playerCount, viewerSeat: viewerSeat ?? 0)
        let isActive = table.activeSeats.indices.contains(seat) ? table.activeSeats[seat] : true
        return HStack(spacing: 3) {
            if seat == viewerSeat {
                Text(verbatim: seatName(seat))
            } else {
                Image(systemName: IdiotSeatStyle.glyph(forRelativeSeat: relative))
                    .foregroundStyle(IdiotSeatStyle.color(forRelativeSeat: relative))
            }
            Text(verbatim: score(seat).formatted())
                .monospacedDigit()
                .strikethrough(!isActive) //out of the game
        }
        .font(.system(.footnote, design: .serif, weight: .semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .opacity(isActive ? 1 : 0.6)
    }

    private func seatName(_ seat: Int) -> String {
        YanivManager.seatName(seat, playerCount: table.playerCount, viewerSeat: viewerSeat)
    }

    private func score(_ seat: Int) -> Int {
        table.scores.indices.contains(seat) ? table.scores[seat] : 0
    }

    /// The bubble in words: what the caption says, whose call ended a round, and every seat's score by name.
    private var spokenStatus: String {
        let waiting = String(localized: "Waiting for opponent", comment: "VoiceOver: the transcript bubble is waiting on the other player")
        var parts = [caption ?? waiting]
        if let callLine { parts.append(callLine) }
        parts += seatOrder.map { seat in
            let isActive = table.activeSeats.indices.contains(seat) ? table.activeSeats[seat] : true
            return YanivManager.labeled(seatName(seat), isActive || gameOver ? YanivManager.scoreText(score(seat)) : YanivManager.eliminatedText)
        }
        return YanivManager.listed(parts)
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon) //a watcher neither won nor lost: the flag, as in every table game

            } else {
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        YanivTranscriptPlayerHand(cards: shownCards)
                            .offset(y: 6)
                    }

                if viewerSeat != nil, !isEliminated {
                    lastPlayRow
                }

                if let callLine {
                    Text(verbatim: callLine)
                        .font(.system(.subheadline, design: .serif, weight: .bold))
                        .foregroundStyle(Color.winYellow)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                }

                scores
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge) //past this three of them are wider than the bubble (VoiceOver reads them at any size)
                    .padding(.horizontal, 8)
            }

            if let caption {
                CaptionTextView(isWaiting: false, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
            } else {
                CaptionTextView(isWaiting: true, altText: "Your turn in Yaniv!", isFinalOverride: false)
            }
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Yaniv", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Yaniv", comment: "VoiceOver accessibility label for the Yaniv game transcript bubble"))
        .accessibilityValue(Text(verbatim: spokenStatus))
        .accessibilityInputLabels([
            Text("Yaniv", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Yaniv game", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Yaniv card game", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
