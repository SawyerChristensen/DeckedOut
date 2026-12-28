//
//  HeartsTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct HeartsTranscriptInvite: View {
    var gameState: HeartsV2GameState? = nil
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

            HeartsTranscriptInviteHand(cardBackName: inviterCardBack)
                .offset(y: 40)
                .frame(height: 150)
                .overlay(alignment: .top) {
                    if isWaitingForPlayers {
                        Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                            .font(.system(.headline, design: .serif, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1) //the one line there is above the cards
                            .padding(.horizontal, 8)
                            .padding(.top)
                    }
                }

            CaptionTextView(isWaiting: false, altText: "Let's Play Hearts!") //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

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
        .accessibilityLabel(Text("Hearts Game Invite", comment: "VoiceOver accessibility label for the Hearts game invite transcript bubble: the game, not the suit"))
        .accessibilityValue(isWaitingForPlayers ? Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)") : Text(verbatim: ""))
        .accessibilityInputLabels([
            Text(verbatim: HeartsManager.gameName),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Hearts game", comment: "Voice Control input label – Hearts game transcript bubble"),
            Text("Hearts Invite", comment: "Voice Control input label – Hearts game invite transcript bubble"),
            Text("Hearts Game Invite", comment: "Voice Control input label – Hearts game invite transcript bubble"),
            Text("Hearts card game", comment: "Voice Control input label – Hearts game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
