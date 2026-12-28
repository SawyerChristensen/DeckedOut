//
//  HeartsPassBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The pass prompt that takes the utility row's place during `.passingPhase`: which way the 3 cards go, a counter, and a
/// confirm button that is disabled until 3 are raised. The counter shakes when a fourth card is tapped. Where the row
/// has no room for the words beside the button, the game view gives them a line of their own above it (`showsPrompt`).
struct HeartsPassBarView: View {
    @EnvironmentObject var game: HeartsManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var scaledButtonHeight: CGFloat = 36
    private var buttonHeight: CGFloat { min(scaledButtonHeight, 44) } //the row it sits in is no taller
    private var tapReach: CGFloat { max(0, (44 - buttonHeight) / 2) } //how far past its top and bottom edge it answers a tap

    let showsPrompt: Bool

    var body: some View {
        HStack(spacing: 8) {
            if showsPrompt {
                Text(verbatim: game.passPrompt ?? "") //a hold hand never opens the pass phase
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            confirmButton
        }
        .frame(maxWidth: .infinity)
    }

    private var confirmButton: some View {
        let count = game.pendingPass.count
        let canConfirm = count == 3
        return Button(action: game.confirmPass) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text(verbatim: "\(count.formatted())/\(3.formatted())")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .fixedSize() //the words beside it give way, never the count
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
            .padding(.vertical, tapReach)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -tapReach)
        .disabled(!canConfirm)
        // Three are already raised: the counter says so by shaking, since a fourth card does nothing.
        .modifier(HeartsShake(shakes: CGFloat(game.refusedPassCount)))
        .animation(.linear(duration: 0.35).speed(motionSpeed), value: game.refusedPassCount)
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

/// A short sideways shake, once each time `shakes` goes up by one: three swings that die away on the way there.
private struct HeartsShake: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let progress = shakes - shakes.rounded(.down)
        return ProjectionTransform(CGAffineTransform(translationX: 6 * sin(progress * .pi * 6) * (1 - progress), y: 0))
    }
}
