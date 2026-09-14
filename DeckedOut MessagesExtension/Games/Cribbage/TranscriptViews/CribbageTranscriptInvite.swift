//
//  CribbageTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

struct CribbageTranscriptInvite: View {
    var gameState: CribbageV2GameState? = nil
    var inviterCardBackOverride: String? = nil //used by the legacy 1v1 path where gameState isn't passed in
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var joinedPlayerCount: Int { gameState?.seats.filter { $0 != CribbageManager.unclaimedSeat }.count ?? 0 }
    private var totalPlayerCount: Int { gameState?.seats.count ?? 0 }
    private var isWaitingForPlayers: Bool {
        guard gameState != nil else { return false }
        return joinedPlayerCount < totalPlayerCount
    }
    private var inviterCardBack: String? {
        if let override = inviterCardBackOverride { return override }
        guard let backs = gameState?.seatCardBacks, joinedPlayerCount > 0 else { return nil }
        let idx = joinedPlayerCount - 1
        return backs.indices.contains(idx) ? backs[idx] : nil
    }

    var body: some View {
        VStack() {

            CribbageTranscriptInviteHand(cardBackName: inviterCardBack)
                .offset(y: 40)
                .frame(height: 150)
                .overlay(alignment: .top) {
                    if isWaitingForPlayers {
                        Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                            .font(.system(.headline, design: .serif, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.top)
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
