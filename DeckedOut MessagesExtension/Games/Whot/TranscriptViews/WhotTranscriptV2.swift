//
//  WhotTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

struct WhotTranscriptV2: View {
    let gameState: WhotV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: WhotTable { gameState.table }
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.winningSeat == seat
    }

    /// What the bubble says under the table. Up to five players and any number of watchers read the same message,
    /// so it is worded for whoever is looking: the winner, the one player they beat head to head, everyone else
    /// once it is over, the player whose turn it is, a player waiting on a named seat, or someone with no seat at
    /// all. Nil while the one other player is being waited on, which has its own caption.
    private var caption: String? {
        if gameOver {
            if playerWon { return String(localized: "I won in Whot!", comment: "Whot template win caption/summary") }
            // Head to head it was the opponent; in a group it is one of several.
            return gameState.isHeadToHead
                ? String(localized: "Your opponent won!", comment: "Win headline when the only other player won the game")
                : WhotManager.gameOverText
        }
        guard let seat = viewerSeat else {
            return String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
        }
        if table.actor == seat { return String(localized: "Your turn in Whot!", comment: "Whot template message caption") }
        return gameState.isHeadToHead ? nil : WhotManager.waitingStatus(for: table, seenFrom: seat)
    }

    /// The seats whose cards the bubble counts, in the order they play: the others clockwise from the viewer.
    /// Someone watching sees every seat, by number.
    private var countedSeats: [Int] {
        guard let viewer = viewerSeat else { return Array(0..<table.playerCount) }
        return (1..<table.playerCount).map { (viewer + $0) % table.playerCount }
    }

    /// `countedSeats` in rows as the table draws them, never more than two names to a row (three seat names side
    /// by side are cut off in the longer languages). With three other seats the one across sits above the viewer's
    /// neighbours, with four the two further round the table do. A watcher's seats are numbers, three to a row.
    private var seatRows: [[Int]] {
        let seats = countedSeats
        guard viewerSeat != nil else {
            return seats.count > 3 ? [Array(seats.prefix(3)), Array(seats.dropFirst(3))] : [seats]
        }
        switch seats.count {
        case 3: return [[seats[1]], [seats[0], seats[2]]]
        case 4: return [[seats[1], seats[2]], [seats[0], seats[3]]]
        default: return [seats]
        }
    }

    private var calledShape: WhotSuit? { table.topCard?.isWhot == true ? table.calledSuit : nil }

    var body: some View {
        VStack {
            if gameOver {
                SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon) //a watcher neither won nor lost: the flag, as in every table game

            } else {
                if let seat = viewerSeat {
                    Color.clear
                        .frame(height: 150)
                        .overlay { //keeps a wide fan from widening the bubble
                            WhotTranscriptPlayerHand(cards: WhotTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                }

                pileRow
                    .padding(.top, viewerSeat == nil ? 14 : 0)

                cardCounts
                    .padding(.horizontal, 8)
            }

            if let caption {
                CaptionTextView(isWaiting: false, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
            } else {
                CaptionTextView(isWaiting: true, altText: "Your turn in Whot!", isFinalOverride: false) //head to head, the opponent's turn: "Waiting for opponent"
            }
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Whot", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text("Whot game", comment: "VoiceOver accessibility label for the Whot game transcript bubble"))
        .accessibilityValue(Text(verbatim: spokenStatus))
        .accessibilityInputLabels([
            Text("Whot", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Whot game", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Whot card game", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }

    /// The pile's top card and, beside it, what the card alone doesn't say: the shape called for a Whot, in its
    /// colour and by name, or the cards a Pick Two or Pick Three has built up for whoever plays next.
    private var pileRow: some View {
        HStack(spacing: 10) {
            if let top = table.topCard {
                WhotCardFaceView(card: top, cardHeight: 60)
                    .shadow(color: .black.opacity(0.15), radius: 4)
            } else {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(width: 42, height: 60)
            }
            if let calledShape {
                HStack(spacing: 5) {
                    Image(systemName: calledShape.sfSymbolName)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(WhotCardFaceView.accentColor(for: calledShape))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.92)))
                    Text(verbatim: calledShape.localizedName)
                        .font(.system(.subheadline, design: .serif, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            } else if let penalty = table.pendingPenalty {
                Text(verbatim: "+\(penalty.amount.formatted())")
                    .font(.system(.headline, design: .serif, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.lossRed))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // beside a card, in a row of fixed height
        .padding(.horizontal, 8)
        .frame(height: 60)
    }

    /// How many cards each seat holds: its name over the number, in `seatRows`' rows. The seat to play is marked,
    /// and a seat on its last card has its number in gold.
    private var cardCounts: some View {
        VStack(spacing: 4) {
            ForEach(Array(seatRows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 6) {
                    ForEach(row, id: \.self) { seat in
                        countCell(seat)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .environment(\.layoutDirection, .leftToRight) // the seats sit where the table has them: the left opponent on the left in every language
    }

    private func countCell(_ seat: Int) -> some View {
        let count = cardCount(seat)
        return VStack(spacing: 0) {
            HStack(spacing: 3) {
                if table.actor == seat {
                    Image(systemName: "arrowtriangle.right.fill")
                        .font(.system(size: 7))
                }
                Text(verbatim: seatName(seat))
                    .lineLimit(1)
                    .minimumScaleFactor(0.42)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge) //two to a row: larger, the word that tells a neighbour from the other is cut off
            }
            .font(.system(.caption2, design: .serif, weight: .regular))
            .foregroundStyle(.white.opacity(0.85))
            Text(verbatim: count.formatted())
                .font(.system(.subheadline, design: .serif, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(count == 1 ? Color.winYellow : .white)
        }
    }

    private func seatName(_ seat: Int) -> String {
        WhotManager.seatName(seat, playerCount: table.playerCount, viewerSeat: viewerSeat)
    }

    private func cardCount(_ seat: Int) -> Int {
        table.hands.indices.contains(seat) ? table.hands[seat].count : 0
    }

    /// The bubble in words: what the caption says, the card on the pile with what it asks, and every seat's count
    /// by name.
    private var spokenStatus: String {
        let waiting = String(localized: "Waiting for opponent", comment: "VoiceOver: the transcript bubble is waiting on the other player")
        var parts = [caption ?? waiting]
        guard !gameOver else { return parts[0] }
        if let top = table.topCard {
            parts.append(calledShape.map { WhotManager.labeled(WhotManager.cardName(top), $0.localizedName) } ?? WhotManager.cardName(top))
        }
        if let penalty = table.pendingPenalty { parts.append(WhotManager.owedText(penalty.amount)) }
        parts += countedSeats.map { WhotManager.cardsLabel(seatName($0), cardCount($0)) } //in turn order, not row by row
        return parts.joined(separator: ", ")
    }
}
