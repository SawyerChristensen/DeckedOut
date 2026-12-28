//
//  YanivModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The line over the button row: what the player is asked to do next, or whom a group's table is waiting on. It has
/// the table's whole width, so that its text is read whole at every size and in every language, which it was not
/// beside a button.
/// With nothing raised it says "Pick cards to discard"; once cards are raised it follows the selection (finish the
/// run, not a combo, tap the deck or a discarded card, what the chosen draw takes).
struct YanivPromptLine: View {
    @EnvironmentObject var game: YanivManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let height: CGFloat               // what the table can spare for it: text that needs more shrinks
    let onMeasure: (CGFloat) -> Void  // what the longest prompt would take at this width

    var body: some View {
        Group {
            if let prompt = game.turnPrompt {
                words(prompt)
                    .foregroundStyle(game.selectionState == .noCombo ? Color.winYellow : Color.white.opacity(0.9))
            } else if let waiting = waitingNote {
                words(waiting)
                    .foregroundStyle(.white.opacity(0.7))
            } else {
                Color.clear
            }
        }
        .minimumScaleFactor(0.5)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background {
            // The room is the longest prompt's whichever is up, so the table doesn't move from one to the next.
            words(YanivManager.chooseDrawText)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onMeasure($0) }
                .hidden()
                .accessibilityHidden(true)
        }
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: game.turnPrompt)
    }

    private func words(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
    }

    /// Whom the table is waiting on. Head to head the waiting pill already says it, and a player who is out of the
    /// game is told so where their cards were.
    private var waitingNote: String? {
        guard game.phase == .idlePhase, !game.is1v1, !game.isEliminated else { return nil }
        return game.waitingStatus
    }
}

/// The middle of the button row (SPEC §5): the one button that does what the prompt over it asks for. Yaniv! while
/// nothing is raised; Play once cards are, which lights when a draw has been chosen on the table. For someone in the
/// chat with no seat, who is never asked for anything, it says that they are watching.
struct YanivModeBarView: View {
    @EnvironmentObject var game: YanivManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var scaledButtonHeight: CGFloat = 36

    let rowHeight: CGFloat // the buttons never grow past the row they sit in, and take a tap over all of its height

    private var buttonHeight: CGFloat { min(scaledButtonHeight, rowHeight) }

    var body: some View {
        Group {
            if game.phase == .playPhase {
                if game.selectionState == .nothing {
                    yanivButton
                } else {
                    playButton
                }
            } else if game.isWatching, game.phase != .gameEndPhase, !game.hasTableNotice {
                watchingBadge
            } else {
                Color.clear
            }
        }
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: game.selectionState)
    }

    /// Here it covers nobody's cards. Smaller before it crowds the row, where Skip and the icons leave it too little
    /// room at the largest text sizes.
    private var watchingBadge: some View {
        ViewThatFits(in: .horizontal) {
            WatchingBadge()
            WatchingBadge()
                .dynamicTypeSize(.large)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Yaniv call

    private var yanivButton: some View {
        let canCall = game.canCallYanivForViewer
        return Button(action: game.callYaniv) {
            Text("Yaniv!", comment: "Yaniv button that calls Yaniv, ending the round early once the viewer's hand is low enough")
                .font(.headline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(.white.opacity(canCall ? 1.0 : 0.4))
                .padding(.horizontal, 12)
                .frame(minHeight: buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(canCall ? 1 : 0.6)
                        .overlay {
                            if canCall {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.winYellow.opacity(0.45))
                            }
                        }
                )
                .frame(height: rowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canCall)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canCall)
        .accessibilityLabel(Text("Yaniv!", comment: "Yaniv button that calls Yaniv, ending the round early once the viewer's hand is low enough"))
        .accessibilityValue(Text(verbatim: YanivManager.handText(game.myHandValue)))
        .accessibilityHint(Text("Calls Yaniv, ending the round.", comment: "Yaniv VoiceOver hint for the Yaniv! button"))
        .accessibilityInputLabels([
            Text("Yaniv", comment: "Yaniv Voice Control input label"),
            Text("Call Yaniv", comment: "Yaniv Voice Control input label")
        ])
    }

    // MARK: - Play

    /// Lit once the raised cards make a discard and the table has been tapped for where the new card comes from.
    private var playButton: some View {
        let canConfirm = game.isSelectionValidCombo && game.pendingSource != nil
        return Button(action: game.confirmDiscard) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text(YanivManager.playLabel)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .fixedSize()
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
            .frame(height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canConfirm)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .accessibilityLabel(Text(YanivManager.playLabel))
        .accessibilityHint(Text("Plays the raised cards.", comment: "Yaniv VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text(YanivManager.playLabel),
            Text("Confirm", comment: "Yaniv Voice Control input label")
        ])
    }
}
