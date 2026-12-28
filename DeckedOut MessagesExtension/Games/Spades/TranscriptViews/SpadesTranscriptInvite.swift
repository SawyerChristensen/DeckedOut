//
//  SpadesTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

struct SpadesTranscriptInvite: View {
    var gameState: SpadesV2GameState? = nil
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

            VStack(spacing: 0) {
                VStack(spacing: 1) { //larger text makes this taller and the bubble with it: the cards make way
                    if isWaitingForPlayers {
                        Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                            .font(.system(.headline, design: .serif, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        // Who you'd be playing with depends on when you join: said before you do.
                        SpadesWholeLine(text: SpadesManager.teamsNote, style: .footnote, smallerStyle: .caption2, design: .serif)
                            .fixedSize(horizontal: false, vertical: true)
                            .opacity(0.85)
                    }
                }
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 6)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .frame(minHeight: 55, alignment: .top)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1) //one bubble's width: past this single words no longer fit it

                SpadesTranscriptInviteHand(cardBackName: inviterCardBack)
                    .frame(height: 95, alignment: .top) //its foot is behind the caption
            }

            CaptionTextView(isWaiting: false, altText: "Let's Play Spades!") //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

        }
        .fixedSize(horizontal: false, vertical: true) //every line at its full height whatever the bubble's height is so far: the height reported below is the one it is then given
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
        .accessibilityLabel(Text("Spades Game Invite", comment: "VoiceOver accessibility label for the Spades game invite transcript bubble: the game, not the suit"))
        .accessibilityValue(isWaitingForPlayers
            ? Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)") + Text(verbatim: ". " + SpadesManager.teamsNote)
            : Text(verbatim: ""))
        .accessibilityInputLabels([
            Text(verbatim: SpadesManager.gameName),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Spades game", comment: "Voice Control input label – Spades game transcript bubble"),
            Text("Spades Invite", comment: "Voice Control input label – Spades game invite transcript bubble"),
            Text("Spades Game Invite", comment: "Voice Control input label – Spades game invite transcript bubble"),
            Text("Spades card game", comment: "Voice Control input label – Spades game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
