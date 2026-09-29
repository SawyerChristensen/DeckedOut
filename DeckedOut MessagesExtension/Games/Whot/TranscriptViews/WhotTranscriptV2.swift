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
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    /// SPEC §6/§0: no designated loser, so only the winner is special-cased — everyone else just gets the plain
    /// "you won" caption, same shape as every other multi-seat game here (Idiot's Idiot-vs-everyone-else aside).
    private var playerWon: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.winningSeat == seat
    }

    /// The other seats, viewer's left-to-right (clockwise) order.
    private var opponentSeatsFromViewer: [Int] {
        guard table.playerCount > 1 else { return [] }
        let start = viewerSeat ?? 0
        return (1..<table.playerCount).map { (start + $0) % table.playerCount }
    }

    var body: some View {
        VStack {
            if gameOver {
                GameOverTranscriptView(playerWon: playerWon)

            } else {
                Color.clear
                    .frame(height: 150)
                    .overlay { //keeps a wide fan from widening the bubble
                        if let seat = viewerSeat {
                            WhotTranscriptPlayerHand(cards: WhotTranscriptPlayerHand.contents(of: table, seat: seat))
                                .offset(y: 6)
                        }
                    }

                pileRow

                cardsLeftRow
            }

            CaptionTextView(isWaiting: !isMyTurn, altText: gameOver ? winMessage : "Your turn in Whot!")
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
        .accessibilityLabel(Text("Whot", comment: "VoiceOver accessibility label for the Whot game transcript bubble"))
        .accessibilityInputLabels([
            Text("Whot", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Whot game", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Whot card game", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }

    private var winMessage: String {
        playerWon ? "I won in Whot!" : "You won in Whot!"
    }

    /// The discard pile's top card plus a called-suit badge, matching `WhotTableView`'s pile but scaled for the bubble.
    private var pileRow: some View {
        ZStack(alignment: .topTrailing) {
            if let top = table.topCard {
                WhotCardFaceView(card: top, cardHeight: 60)
                    .shadow(color: .black.opacity(0.15), radius: 4)
            } else {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(width: 42, height: 60)
            }
            if table.topCard?.isWhot == true, let calledSuit = table.calledSuit {
                Image(systemName: calledSuit.sfSymbolName)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(Circle().fill(.black.opacity(0.55)))
                    .offset(x: 4, y: -4)
            }
        }
    }

    /// "Left Opponent · Cards left: 5    Opponent · Cards left: 3": each opponent's remaining hand size, capped
    /// implicitly by there being at most 4 of them (SPEC §6's "per opponent" form; the hand fan above already
    /// covers the viewer's own count).
    private var cardsLeftRow: some View {
        HStack(spacing: 14) {
            ForEach(opponentSeatsFromViewer, id: \.self) { seat in
                let count = table.hands.indices.contains(seat) ? table.hands[seat].count : 0
                VStack(spacing: 1) {
                    Text(verbatim: WhotManager.seatName(seat, playerCount: table.playerCount, viewerSeat: viewerSeat))
                        .font(.caption2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(String(localized: "Cards left: \(count)", comment: "Whot transcript: how many cards an opponent has left. %lld is the count"))
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .foregroundStyle(.white)
    }
}
