//
//  WhotTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

struct WhotTranscriptInvite: View {
    var gameState: WhotV2GameState? = nil
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var joinedPlayerCount: Int { gameState?.claimedSeatCount ?? 0 }
    private var totalPlayerCount: Int { gameState?.seats.count ?? 0 }
    private var isWaitingForPlayers: Bool {
        guard gameState != nil else { return false }
        return joinedPlayerCount < totalPlayerCount
    }
    private var inviterCardBack: String? { gameState?.senderCardBack } //the creator's, or the newest joiner's

    var body: some View {
        VStack() {

            Color.clear
                .frame(height: 150)
                .overlay { //a word of five letters makes a fan wider than the bubble: here it can't widen the line over it past the bubble's sides
                    WhotTranscriptInviteHand(cardBackName: inviterCardBack)
                        .offset(y: 40)
                }
                .overlay(alignment: .top) {
                    if isWaitingForPlayers {
                        Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                            .font(.system(.headline, design: .serif, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // it stands over the cards, in the room they leave
                            .padding(.top)
                            .padding(.horizontal, 8)
                    }
                }

            CaptionTextView(isWaiting: false, altText: "Let's Play Whot!") //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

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
        .accessibilityLabel(Text("Whot Game Invite", comment: "VoiceOver accessibility label for the Whot game invite transcript bubble"))
        .accessibilityValue(isWaitingForPlayers ? Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)") : Text(verbatim: ""))
        .accessibilityInputLabels([
            Text("Whot", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Whot game", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Whot Invite", comment: "Voice Control input label – Whot game invite transcript bubble"),
            Text("Whot Game Invite", comment: "Voice Control input label – Whot game invite transcript bubble"),
            Text("Whot card game", comment: "Voice Control input label – Whot game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
