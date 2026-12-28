//
//  IdiotTranscriptV2.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

struct IdiotTranscriptV2: View {
    let gameState: IdiotV2GameState
    let localParticipantID: UUID
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var table: IdiotTable { gameState.table }
    private var variant: IdiotVariant { table.rules } //the name follows the payload, so every participant sees the same game
    private var viewerSeat: Int? { gameState.seats.firstIndex(of: localParticipantID) } //nil for a group member watching without a seat
    private var gameOver: Bool { table.phase == .gameOver }
    private var isMyTurn: Bool {
        guard let seat = viewerSeat else { return false }
        return table.actor == seat
    }
    /// The last player with cards. Everyone else who sat down has won (the game's win tracking counts them all).
    private var viewerIsTheIdiot: Bool {
        guard gameOver, let seat = viewerSeat else { return false }
        return table.idiotSeat == seat
    }
    private var playerWon: Bool {
        guard gameOver, viewerSeat != nil else { return false }
        return !viewerIsTheIdiot
    }

    /// Two players: the caption bar's own "Waiting for opponent…" says it. With more, the caption names the seat.
    private var waitsOnTheOpponent: Bool {
        !gameOver && viewerSeat != nil && !isMyTurn && table.playerCount == 2
    }

    /// What the bubble says under the table. Up to five players and any number of watchers read the same message,
    /// so it is worded for whoever is looking: someone who got out, the one left holding cards, the player whose
    /// turn it is, a player waiting on a named seat, or someone with no seat at all.
    private var caption: String {
        if gameOver {
            // As every table game ends: "I won" for a winner, "Your opponent won!" for the loser of a two-person game,
            // and the plain ending for everyone else (the one left holding cards in a group, or someone watching).
            if playerWon { return variant.gameOverCaption(senderWon: true) }
            if viewerSeat != nil, gameState.isHeadToHead { return String(localized: "Your opponent won!", comment: "Win headline when the only other player won the game") }
            return String(localized: "Game over!", comment: "Caption under a finished game's bubble for everyone who didn't win it")
        }
        guard let seat = viewerSeat else {
            return String(localized: "Watching", comment: "Label over the table for someone in the conversation who has no seat in this game and is following it")
        }
        if isMyTurn { return variant.turnCaption }
        return IdiotManager.waitingStatus(for: table, seenFrom: seat) ?? ""
    }

    /// "Pile 6 · Draw 12": what's left to play on and to draw.
    private var pileLine: String {
        String(localized: "Pile \(table.pile.count) · Draw \(table.stock.count)", comment: "Idiot transcript line under the hand. The first %lld is how many cards are in the discard pile, the second how many are left in the face-down draw pile")
    }

    /// What VoiceOver reads after the game's name. The trophy and the loss mark are pictures, so the one left
    /// holding cards is told so in words; while the game is on, it is the caption and what lies on the table.
    private var spokenStatus: String {
        if gameOver { return viewerIsTheIdiot ? variant.lastPlaceMessage : caption }
        return [caption, pileLine].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    // MARK: - The Transcript View
    var body: some View {
        VStack {
            if gameOver {
                SeatedGameOverMark(playerWon: viewerSeat == nil ? nil : playerWon) //someone who only watched gets the flag: no trophy, no loss
            } else {
                if let seat = viewerSeat {
                    Color.clear
                        .frame(height: 150)
                        .overlay { //keeps a wide fan from widening the bubble
                            viewerCards(seat: seat)
                                .offset(y: 6)
                        }
                }

                pileRow
                    .padding(.top, viewerSeat == nil ? 14 : 0)
            }

            CaptionTextView(isWaiting: waitsOnTheOpponent, altText: caption, altTextIsLocalized: true, isFinalOverride: gameOver)
        }
        .onAppear {
            if playerWon {
                WinTracker.shared.recordWinOnce(for: "Idiot", sessionID: gameState.sessionID)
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
        .accessibilityLabel(Text(verbatim: variant.displayName))
        .accessibilityValue(Text(verbatim: spokenStatus))
        .accessibilityInputLabels([
            Text("Idiot", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Idiot game", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Idiot card game", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }

    /// What the viewer plays from next: the hand, the face-up cards once it is gone, the backs of the face-down
    /// cards after that, and once they are out, that they are and where they placed.
    @ViewBuilder
    private func viewerCards(seat: Int) -> some View {
        if let place = table.finishOrder.firstIndex(of: seat) {
            VStack(spacing: 4) {
                Text(verbatim: IdiotManager.madeItOutText)
                    .font(.system(.title3, design: .serif, weight: .bold))
                    .lineLimit(2)
                Text("Place \(place + 1)", comment: "Idiot finished-seat badge: the order this seat went out in, 1 = first out (Idiot's own seat is always last). %lld is the place number")
                    .font(.system(.headline, design: .serif, weight: .semibold))
                    .lineLimit(1)
            }
            .minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // as large as the room above the pile's row lets it be read whole
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
        } else if table.phase == .playing, table.zoneInPlay(forSeat: seat) == .faceDown {
            IdiotTranscriptPlayerHand(cards: table.faceDown[seat].compactMap { $0 }, isFaceDown: true)
        } else {
            IdiotTranscriptPlayerHand(cards: IdiotTranscriptPlayerHand.contents(of: table, seat: seat))
        }
    }

    /// The pile's top card and the two counts, or on an empty pile the counts alone, in the middle. Always the same
    /// height, so one game's bubbles don't change size from message to message.
    private var pileRow: some View {
        HStack(spacing: 10) {
            if let top = table.pile.last {
                CardView(frontImage: top.imageName, cardHeight: 60)
                    .shadow(color: .black.opacity(0.15), radius: 4)
                    .frame(width: 42, height: 60)
            }
            Text(pileLine)
                .font(.system(.subheadline, design: .serif, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5) // the counts are what the line is for, and the last one is at its end
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .padding(.horizontal, 8)
        .frame(height: 60)
    }
}
