//
//  EuchreDiscardBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The dealer's discard prompt, in the utility row during `.discardPhase`: a confirm button that stays dim until a card is raised.
struct EuchreDiscardBarView: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 36

    var body: some View {
        HStack(spacing: 8) {
            Text("Choose a card to discard", comment: "Euchre prompt shown to the dealer after picking up the up-card")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            confirmButton
        }
    }

    private var confirmButton: some View {
        let canConfirm = game.pendingDiscard != nil
        return Button(action: game.confirmDiscard) {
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
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .accessibilityLabel(Text("Discard", comment: "Euchre button that confirms the dealer's discard"))
        .accessibilityHint(Text("Discards the selected card.", comment: "Euchre VoiceOver hint for the confirm discard button"))
        .accessibilityInputLabels([
            Text("Discard", comment: "Euchre Voice Control input label"),
            Text("Confirm", comment: "Euchre Voice Control input label"),
            Text("Confirm discard", comment: "Euchre Voice Control input label")
        ])
    }
}
