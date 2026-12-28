//
//  ScopaTranscriptInvite.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

struct ScopaTranscriptInvite: View {
    var gameState: ScopaV2GameState? = nil
    var onHeightChange: ((CGFloat) -> Void)? = nil

    private var joinedPlayerCount: Int { gameState?.claimedSeatCount ?? 0 }
    private var totalPlayerCount: Int { gameState?.seats.count ?? 0 }
    /// A group's lobby with seats still open. A two-person game has no lobby and shows no count.
    private var isWaitingForPlayers: Bool {
        guard gameState != nil else { return false }
        return joinedPlayerCount < totalPlayerCount
    }
    private var inviterCardBack: String? { gameState?.senderCardBack } //the creator's, or the newest joiner's
    /// Four play in two teams, and who your partner is depends on when you join: said while seats are still open.
    private var showsTeamsNote: Bool { isWaitingForPlayers && totalPlayerCount == 4 }

    /// What VoiceOver reads after the game's name: the invitation, how full the lobby is, and how teams are made.
    private var spokenValue: String {
        let invitation = String(localized: "Let's Play Scopa!", comment: "Scopa invite caption/summary")
        guard isWaitingForPlayers else { return invitation }
        let joined = String(localized: "Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
        return ScopaManager.listed(showsTeamsNote ? [invitation, joined, ScopaManager.teamsNote] : [invitation, joined])
    }

    var body: some View {
        VStack() {

            Color.clear
                .frame(height: 150)
                .overlay { //a word of five letters makes a fan wider than the bubble: here it can't widen the lines over it past the bubble's edges
                    ScopaTranscriptInviteHand(cardBackName: inviterCardBack)
                        .offset(y: 40)
                }
                .overlay(alignment: .top) {
                    if isWaitingForPlayers {
                        VStack(spacing: 1) {
                            Text("Joined: \(joinedPlayerCount) / \(totalPlayerCount)")
                                .font(.system(.headline, design: .serif, weight: .semibold))
                                .minimumScaleFactor(0.6)
                            if showsTeamsNote {
                                Text(verbatim: ScopaManager.teamsNote)
                                    .font(.system(.footnote, design: .serif, weight: .semibold))
                                    .opacity(0.85)
                                    .minimumScaleFactor(0.45)
                            }
                        }
                        .lineLimit(1)
                        .dynamicTypeSize(...(showsTeamsNote ? DynamicTypeSize.xxLarge : .accessibility1)) //they stand over the cards, in the room those leave
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.top, showsTeamsNote ? 8 : 16)
                    }
                }

            CaptionTextView(isWaiting: false, altText: "Let's Play Scopa!") //technically the player IS waiting, but that bool is to display "waiting for opponent..." or not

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
        .accessibilityLabel(Text("Scopa", comment: "VoiceOver accessibility label for the Scopa game invite transcript bubble"))
        .accessibilityValue(Text(verbatim: spokenValue))
        .accessibilityInputLabels([
            Text("Scopa", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Card Game", comment: "Voice Control input label – generic phrase for a card game"),
            Text("Scopa game", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Scopa Invite", comment: "Voice Control input label – Scopa game invite transcript bubble"),
            Text("Scopa Game Invite", comment: "Voice Control input label – Scopa game invite transcript bubble"),
            Text("Scopa card game", comment: "Voice Control input label – Scopa game transcript bubble"),
            Text("Open card game", comment: "Voice Control input label – open the card game from the transcript bubble"),
        ])
    }
}
