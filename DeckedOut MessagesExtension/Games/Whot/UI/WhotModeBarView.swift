//
//  WhotModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The utility-row prompt that changes with the viewer's turn (SPEC §5): "Pick a card" with nothing raised, a Play
/// button once a card is raised (gated on a called suit for a raised Whot), a Draw button when there's no legal
/// play, and a "Waiting for X…" note otherwise.
struct WhotModeBarView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 36

    @ViewBuilder
    var body: some View {
        switch game.phase {
        case .playPhase:
            if let card = game.selectedCard {
                HStack(spacing: 8) {
                    if card.isWhot {
                        hintText(Text("Name a shape", comment: "Whot mode-bar hint shown while a raised Whot card is waiting for its called suit"))
                    }
                    Spacer(minLength: 0)
                    playButton(for: card)
                }
            } else if game.mustDrawForViewer {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    drawButton
                }
            } else {
                hintText(Text("Pick a card", comment: "Whot mode-bar prompt shown on the player's turn before a hand card is raised"))
            }
        default:
            if showsWaitingHint {
                hintText(Text("Waiting for \(game.seatName(game.displayTable.actor ?? game.viewerSeat))…", comment: "Whot note in the utility row while another seat is playing. %@ is that seat's name, e.g. Left Opponent"), opacity: 0.7)
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    private var showsWaitingHint: Bool {
        game.phase == .idlePhase && game.mySeat != nil && game.lobbyIsFull
    }

    private func hintText(_ text: Text, opacity: Double = 0.85) -> some View {
        text
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(opacity))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Play

    private func playButton(for card: WhotCard) -> some View {
        let canConfirm = !card.isWhot || game.pendingCalledSuit != nil
        return Button(action: game.confirmPlay) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text("Play", comment: "Whot button that plays the raised card")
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
        .disabled(!canConfirm)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canConfirm)
        .accessibilityLabel(Text("Play", comment: "Whot VoiceOver label for the button that plays the raised card"))
        .accessibilityHint(Text("Plays the raised card.", comment: "Whot VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text("Play", comment: "Whot Voice Control input label"),
            Text("Confirm", comment: "Whot Voice Control input label")
        ])
    }

    // MARK: - Draw

    private var drawLabel: String {
        game.pendingPenaltyDescription ?? String(localized: "Draw a card", comment: "Whot mode-bar button that draws one card, shown when the viewer has no legal play and no pick penalty is pending")
    }

    private var drawButton: some View {
        Button(action: game.drawCard) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.arrow.down")
                    .font(.headline)
                Text(verbatim: drawLabel)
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
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: drawLabel))
        .accessibilityHint(Text("Draws from the market.", comment: "Whot VoiceOver hint for the draw button"))
        .accessibilityInputLabels([
            Text("Draw", comment: "Whot Voice Control input label"),
            Text(verbatim: drawLabel)
        ])
    }
}
