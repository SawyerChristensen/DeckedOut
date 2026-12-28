//
//  CribbageTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

struct CribbageTranscriptInvite: View {
    let gameState: CribbageV2GameState
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var isWaitingForPlayers: Bool { gameState.hasOpenSeat } // a head-to-head invite has no seats to fill
    /// The back of whoever sent this bubble: the inviter, or the player who has just joined.
    private var senderCardBack: String? {
        guard let seat = gameState.senderSeat, gameState.seats.indices.contains(seat) else { return nil }
        return gameState.cardBacks[seat]
    }

    /// What VoiceOver reads after the game's name: the invitation, and how many are in while there are seats to fill.
    private var spokenValue: String {
        let invitation = String(localized: "Let's Play Cribbage!", comment: "Cribbage invite transcript caption text")
        guard isWaitingForPlayers else { return invitation }
        return invitation + " " + String(localized: "Joined: \(gameState.claimedSeatCount) / \(gameState.seats.count)")
    }

    var body: some View {
        VStack() {

            Color.clear
                .frame(height: 150)
                .overlay { //the fan is wider than the bubble: here it can't widen the line over it past the bubble's edges
                    CribbageTranscriptInviteHand(cardBackName: senderCardBack)
                        .offset(y: 40)
                }
                .overlay(alignment: .top) {
                    if isWaitingForPlayers {
                        InviteJoinedText(joined: gameState.claimedSeatCount, seats: gameState.seats.count)
                    }
                }

            CaptionTextView(isWaiting: false, altText: "Let's Play Cribbage!") //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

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
        .accessibilityLabel(Text("Cribbage", comment: "VoiceOver accessibility label for the Cribbage game invite transcript bubble"))
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityInputLabels([
            Text("Cribbage", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Cribbage game", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Cribbage Invite", comment: "Voice Control input label – Cribbage game invite transcript bubble"),
            Text("Cribbage Game Invite", comment: "Voice Control input label – Cribbage game invite transcript bubble"),
            Text("Cribbage card game", comment: "Voice Control input label – Cribbage game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
