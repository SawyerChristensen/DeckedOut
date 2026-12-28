//
//  EuchreTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct EuchreTranscriptInvite: View {
    var gameState: EuchreV2GameState? = nil
    var onHeightChange: ((CGFloat) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var joinedPlayerCount: Int { gameState?.claimedSeatCount ?? 0 }
    private var totalPlayerCount: Int { gameState?.seats.count ?? 0 }
    private var isWaitingForPlayers: Bool {
        guard gameState != nil else { return false }
        return joinedPlayerCount < totalPlayerCount
    }
    /// Large text: the note about the teams takes a second line, and the cards move down to make room for it.
    private var noteWraps: Bool { isWaitingForPlayers && dynamicTypeSize > .xLarge }
    private var inviterCardBack: String? { gameState?.senderCardBack } //the creator's, or the newest joiner's

    var body: some View {
        VStack() {

            Color.clear
                .frame(height: noteWraps ? 180 : 150)
                .overlay { //the fan is wider than the bubble: here it can't widen the lines over it past the bubble's edges
                    EuchreTranscriptInviteHand(cardBackName: inviterCardBack)
                        .offset(y: noteWraps ? 55 : 40)
                }
                .overlay(alignment: .top) {
                    if isWaitingForPlayers {
                        VStack(spacing: 1) {
                            Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                                .font(.system(.headline, design: .serif, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6) //a second line would push the note under it onto the cards
                            Text(verbatim: EuchreManager.teamsNote) //who you'd be playing with depends on when you join: said before you do
                                .font(.system(.footnote, design: .serif, weight: .semibold))
                                .opacity(0.85)
                                .lineLimit(noteWraps ? 2 : 1)
                                .minimumScaleFactor(0.6)
                                .multilineTextAlignment(.center)
                        }
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //past this the lines would hide the cards that spell the invitation
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 2) //in case a line reaches the cards
                        .padding(.horizontal, 10)
                        .padding(.top, 8)
                    }
                }

            CaptionTextView(isWaiting: false, altText: "Let's Play Euchre!") //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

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
        .accessibilityLabel(Text("Euchre Game Invite", comment: "Voice Control input label – Euchre game invite transcript bubble"))
        .accessibilityValue(isWaitingForPlayers
            ? Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)") + Text(verbatim: ". " + EuchreManager.teamsNote)
            : Text(verbatim: ""))
        .accessibilityInputLabels([
            Text("Euchre", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Euchre game", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Euchre Invite", comment: "Voice Control input label – Euchre game invite transcript bubble"),
            Text("Euchre Game Invite", comment: "Voice Control input label – Euchre game invite transcript bubble"),
            Text("Euchre card game", comment: "Voice Control input label – Euchre game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
