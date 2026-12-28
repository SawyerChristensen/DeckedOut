//
//  ScopaModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The line between the table and the buttons that says what the table is waiting for (SPEC §5): "Pick a card"
/// at the viewer's turn, then what the raised card will take or that it stays on the table; whose turn it is
/// otherwise. (Who won is on the card that is over the table by then.) It has the table's whole width to itself, so the longest
/// translation still fits beside nothing. A tap that could do nothing makes it flash, so the reason is seen.
struct ScopaModeBarView: View {
    @EnvironmentObject var game: ScopaManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    /// False where the waiting pill is up and says the same thing (a two-person game waiting on the opponent).
    let showsWaiting: Bool

    @State private var isFlashing = false
    @State private var shake: CGFloat = 0

    private var message: (text: String, isPrompt: Bool)? {
        if let hint = game.selectionHint { return (hint, true) }
        if showsWaiting, game.phase == .idlePhase, let waiting = game.waitingStatus { return (waiting, false) }
        return nil
    }

    var body: some View {
        let message = message
        Text(verbatim: message?.text ?? " ")
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(isFlashing ? 1 : (message?.isPrompt == true ? 0.9 : 0.7)))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .scaleEffect(isFlashing ? 1.08 : 1)
            .offset(x: shake)
            .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: message?.text)
            .accessibilityHidden(message == nil)
            .onChange(of: game.refusedTapCount) { _, _ in flash() }
    }

    /// The line swells and brightens for a moment, and (unless motion is reduced) shakes its head.
    private func flash() {
        withAnimation(.easeOut(duration: 0.12).speed(motionSpeed)) { isFlashing = true }
        withAnimation(.easeIn(duration: 0.3).delay(0.45).speed(motionSpeed)) { isFlashing = false }
        guard !reduceMotion else { return }
        shake = 7
        withAnimation(.spring(response: 0.22, dampingFraction: 0.22)) { shake = 0 }
    }
}

/// Plays the raised card with the table cards picked for it. Enabled once they are a legal capture (or the card
/// has nothing to take).
struct ScopaPlayButton: View {
    @EnvironmentObject var game: ScopaManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    let rowHeight: CGFloat // the row it stands in
    @ScaledMetric(relativeTo: .headline) private var scaledButtonHeight: CGFloat = 36
    private var buttonHeight: CGFloat { min(scaledButtonHeight, rowHeight) }
    /// What the button takes a tap for above and below what is drawn, to make 44 pt. Taken back outside it.
    private var tapMargin: CGFloat { max(0, (44 - buttonHeight) / 2) }

    var body: some View {
        let canConfirm = game.isSelectionPlayable
        Button(action: game.confirmPlay) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text(ScopaManager.playLabel)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white.opacity(canConfirm ? 1.0 : 0.5))
            .padding(.horizontal, 18)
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
            .padding(.vertical, tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -tapMargin)
        .disabled(!canConfirm)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //a row of fixed height between the rules and card-size buttons
        .accessibilityLabel(Text(ScopaManager.playLabel))
        .accessibilityHint(Text("Plays the raised card.", comment: "Scopa VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text(ScopaManager.playLabel),
            Text("Confirm", comment: "Scopa Voice Control input label")
        ])
    }
}
