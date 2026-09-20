//
//  HeartsPassBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The pass prompt that takes the utility row's place during `.passingPhase`: which way the 3 cards go, a counter, and a confirm button that stays dim until 3 are raised.
struct HeartsPassBarView: View {
    @EnvironmentObject var game: HeartsManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 36

    var body: some View {
        HStack(spacing: 8) {
            directionText
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            confirmButton
        }
    }

    private var directionText: Text {
        switch game.passDirection {
        case .left:   return Text("Pass 3 cards left", comment: "Hearts prompt: choose 3 cards to pass to the player on your left")
        case .right:  return Text("Pass 3 cards right", comment: "Hearts prompt: choose 3 cards to pass to the player on your right")
        case .across: return Text("Pass 3 cards across", comment: "Hearts prompt: choose 3 cards to pass to the player across the table")
        case .hold:   return Text(verbatim: "") //a hold hand never opens the pass phase
        }
    }

    private var confirmButton: some View {
        let count = game.pendingPass.count
        let canConfirm = count == 3
        return Button(action: game.confirmPass) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text(verbatim: "\(count)/3")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .monospacedDigit()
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
        .accessibilityLabel(Text("Pass", comment: "Hearts button that confirms the 3 cards picked to pass"))
        .accessibilityValue(Text("\(count) of 3 selected", comment: "Hearts VoiceOver value for the pass button. First %lld is how many cards are raised for the pass, the number 3 is how many are needed"))
        .accessibilityHint(Text("Passes the selected cards.", comment: "Hearts VoiceOver hint for the confirm pass button"))
        .accessibilityInputLabels([
            Text("Pass", comment: "Hearts Voice Control input label"),
            Text("Confirm", comment: "Hearts Voice Control input label"),
            Text("Confirm pass", comment: "Hearts Voice Control input label")
        ])
    }
}
