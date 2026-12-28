//
//  YanivTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

struct YanivTranscriptInvite: View {
    var gameState: YanivV2GameState? = nil
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var joinedPlayerCount: Int { gameState?.claimedSeatCount ?? 0 }
    private var totalPlayerCount: Int { gameState?.seats.count ?? 0 }
    private var isWaitingForPlayers: Bool {
        guard gameState != nil else { return false }
        return joinedPlayerCount < totalPlayerCount
    }
    private var inviterCardBack: String? { gameState?.senderCardBack } //the creator's, or the newest joiner's

    /// What VoiceOver reads after the game's name: the invitation, and how full the lobby is.
    private var spokenValue: String {
        let invitation = String(localized: "Let's Play Yaniv!", comment: "Yaniv invite caption/summary")
        guard isWaitingForPlayers else { return invitation }
        return YanivManager.listed([invitation, String(localized: "Joined: \(joinedPlayerCount) / \(totalPlayerCount)")])
    }

    var body: some View {
        VStack() {

            YanivTranscriptInviteHand(cardBackName: inviterCardBack)
                .offset(y: 40)
                .frame(height: 150)
                .overlay(alignment: .top) {
                    if isWaitingForPlayers {
                        Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                            .font(.system(.headline, design: .serif, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .dynamicTypeSize(...DynamicTypeSize.accessibility1) //it stands over the cards, in the room they leave
                            .padding(.top)
                            .padding(.horizontal, 8)
                    }
                }

            CaptionTextView(isWaiting: false, altText: "Let's Play Yaniv!") //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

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
        .accessibilityLabel(Text("Yaniv", comment: "VoiceOver accessibility label for the Yaniv game invite transcript bubble"))
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityInputLabels([
            Text("Yaniv", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Yaniv game", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Yaniv Invite", comment: "Voice Control input label – Yaniv game invite transcript bubble"),
            Text("Yaniv Game Invite", comment: "Voice Control input label – Yaniv game invite transcript bubble"),
            Text("Yaniv card game", comment: "Voice Control input label – Yaniv game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
