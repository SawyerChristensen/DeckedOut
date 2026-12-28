//
//  EuchreDiscardBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The dealer's discard, in the utility row during `.discardPhase`: a confirm button that stays dim until a card is raised.
/// What it is waiting for is said on the line above it (`EuchreDiscardPromptView`), where a bid's prompt is: beside the
/// button the sentence had a third of the row, and most languages were cut off there one text size up.
struct EuchreDiscardBarView: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var scaledButtonHeight: CGFloat = 36
    private var buttonHeight: CGFloat { min(scaledButtonHeight, 44) } //the utility row is 44 points tall

    var body: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            confirmButton
        }
    }

    private var confirmButton: some View {
        let canConfirm = game.pendingDiscard != nil
        let room = EuchreTapRoom.beside(buttonHeight)
        return EuchreButton(room: EdgeInsets(top: room, leading: 0, bottom: room, trailing: 0), action: game.confirmDiscard) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text("Discard", comment: "Euchre button that confirms the dealer's discard")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white.opacity(canConfirm ? 1.0 : 0.5))
            .padding(.horizontal, 12)
            .frame(minHeight: buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(canConfirm ? 1 : 0.6)
                    .overlay {
                        if canConfirm {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.green.opacity(0.35))
                        }
                    }
            )
        }
        .disabled(!canConfirm) //nothing is raised yet: VoiceOver reads the button as dimmed, where a live one would do nothing and say nothing
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .accessibilityLabel(Text("Discard", comment: "Euchre button that confirms the dealer's discard"))
        .accessibilityHint(Text("Discards the selected card.", comment: "Euchre VoiceOver hint for the confirm discard button"))
        .accessibilityInputLabels([
            Text("Discard", comment: "Euchre Voice Control input label"),
            Text("Confirm", comment: "Euchre Voice Control input label"),
            Text("Confirm discard", comment: "Euchre Voice Control input label")
        ])
        .accessibilityShowsLargeContentViewer { Text("Discard", comment: "Euchre button that confirms the dealer's discard") }
    }
}

/// The line above the discard button, along the near edge of the table where a bid's prompt lies: what the dealer is
/// being asked to do. It has the table's width to itself, so it is said whole on one line in every language.
struct EuchreDiscardPromptView: View {
    var body: some View {
        Text(verbatim: EuchreManager.discardPrompt)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(0.9))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityShowsLargeContentViewer()
    }
}
