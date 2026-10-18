//
//  IdiotTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct IdiotTranscriptInvite: View {
    var gameState: IdiotV2GameState? = nil
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var joinedPlayerCount: Int { gameState?.seats.filter { $0 != IdiotManager.unclaimedSeat }.count ?? 0 }
    private var totalPlayerCount: Int { gameState?.seats.count ?? 0 }
    private var isWaitingForPlayers: Bool {
        guard gameState != nil else { return false }
        return joinedPlayerCount < totalPlayerCount
    }
    /// Name and chant follow the payload's rules, so every participant sees the creator's game.
    private var variant: IdiotVariant { gameState?.table.rules ?? .idiot }
    private var inviterCardBack: String? {
        guard let backs = gameState?.seatCardBacks, joinedPlayerCount > 0 else { return nil }
        let idx = joinedPlayerCount - 1
        return backs.indices.contains(idx) ? backs[idx] : nil
    }

    var body: some View {
        VStack() {

            IdiotTranscriptInviteHand(cardBackName: inviterCardBack, variant: variant)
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

            CaptionTextView(isWaiting: false, altText: variant.inviteCaption, altTextIsLocalized: true, isFinalOverride: false) //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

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
        .accessibilityInputLabels([
            Text("Idiot", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Idiot game", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Idiot Invite", comment: "Voice Control input label – Idiot game invite transcript bubble"),
            Text("Idiot Game Invite", comment: "Voice Control input label – Idiot game invite transcript bubble"),
            Text("Idiot card game", comment: "Voice Control input label – Idiot game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
