//
//  WhotModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The middle of the utility row: what the turn asks, in a few words, and on the viewer's turn the one button the
/// turn needs.
///
/// The words are a prompt (pick a card, name a shape, answer a pick with the 2 or 5 held) or who the table is
/// waiting for. The button is Play once a card is raised and Draw when nothing can be played. What has just
/// happened, and the warning that the next tap ends the game, are longer and have the line above this row:
/// `WhotNoticeLineView`.
struct WhotModeBarView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var scaledButtonHeight: CGFloat = 36
    private var buttonHeight: CGFloat { min(scaledButtonHeight, 44) } // the row it sits in doesn't grow past this
    private var tapMargin: CGFloat { (44 - buttonHeight) / 2 } // what the button is short of a 44 point tap target, above and below

    var body: some View {
        HStack(spacing: 8) {
            if let line {
                Text(verbatim: line.text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(line.isPrompt ? 0.85 : 0.7))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
                    .id(line.text)
            } else {
                Spacer(minLength: 0)
            }
            if game.phase == .playPhase {
                if game.selectedCard != nil {
                    playButton
                        .layoutPriority(1) //its word is what the turn needs: the hint beside it wraps and shrinks first
                } else if game.mustDrawForViewer {
                    drawButton
                }
            }
        }
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: line?.text)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //a row of fixed height between the rules and skip buttons
    }

    /// The only words that ever share the row with a button are "Name a shape", beside Play.
    private var line: (text: String, isPrompt: Bool)? {
        switch game.phase {
        case .playPhase:
            if game.selectedCard != nil {
                guard game.raisedCardNeedsShape, game.pendingCalledSuit == nil else { return nil }
                return (String(localized: "Name a shape", comment: "Whot mode-bar hint shown while a raised Whot card is waiting for its called suit"), true)
            }
            if let penalty = game.penaltyOnViewer {
                return game.mustDrawForViewer ? nil : (WhotManager.answerHint(for: penalty), true) //the Draw button says how many
            }
            return game.mustDrawForViewer ? nil : (String(localized: "Pick a card", comment: "Whot mode-bar prompt shown on the player's turn before a hand card is raised"), true)
        case .idlePhase:
            // Head to head the pill on the felt already says who: there is only one opponent to wait for.
            guard !game.is1v1, let waiting = game.waitingStatus else { return nil }
            return (waiting, false)
        case .animationPhase, .gameEndPhase:
            return nil
        }
    }

    // MARK: - Play

    private var playButton: some View {
        let canConfirm = game.canConfirmPlay
        return Button(action: game.confirmPlay) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text(WhotManager.playLabel)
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
            .padding(.vertical, tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -tapMargin) //the tap target is taller than the button; the row is laid out for the button
        .disabled(!canConfirm)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .accessibilityLabel(Text(WhotManager.playLabel))
        .accessibilityHint(game.nextTapEndsGameOnCount // a raised 14 the market can't cover: VoiceOver hears the warning the line above shows
            ? Text(verbatim: WhotManager.endsGameHint)
            : Text("Plays the raised card.", comment: "Whot VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text(WhotManager.playLabel),
            Text("Confirm", comment: "Whot Voice Control input label")
        ])
    }

    // MARK: - Draw

    private var drawButton: some View {
        let label = WhotManager.drawLabel(game.displayTable.drawAmount)
        return Button(action: game.drawCard) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.down")
                    .font(.headline)
                Text(verbatim: label)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minHeight: buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.green.opacity(0.35))
                    }
            )
            .padding(.vertical, tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -tapMargin)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityHint(game.nextTapEndsGameOnCount
            ? Text(verbatim: WhotManager.endsGameHint)
            : Text("Draws from the market.", comment: "Whot VoiceOver hint for the draw button"))
        .accessibilityInputLabels([
            Text("Draw", comment: "Whot Voice Control input label"),
            Text(verbatim: label)
        ])
    }
}

/// The line above the utility row, as wide as the table: the warning that the next tap ends the game (the market
/// can't cover it), or whatever just happened that the cards don't show (a skip, a Hold On, a last card, the market
/// turned over; up for a moment). A line of its own, so that the longest of them in the longest language never has
/// to share a row with the Draw button. Its height is the same with nothing to say, so the table keeps still as
/// lines come and go while cards are flying.
struct WhotNoticeLineView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let height: CGFloat

    var body: some View {
        ZStack {
            if let line {
                Text(verbatim: line.text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(line.isWarning ? Color.winYellow : .white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6) // only two long seat names skipped at once, at the largest text, come near it
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
                    .id(line.text)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: line?.text)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge) //two lines at a fixed height, like the row under it
    }

    private var line: (text: String, isWarning: Bool)? {
        if game.phase == .gameEndPhase { return nil } //the result says it, over the table
        if game.nextTapEndsGameOnCount { return (WhotManager.endsGameHint, true) }
        if let notice = game.notice { return (game.lines(for: notice).joined(separator: "\n"), false) }
        return nil
    }
}
