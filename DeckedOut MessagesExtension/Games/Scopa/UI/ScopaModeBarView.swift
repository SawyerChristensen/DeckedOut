//
//  ScopaModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/28/26.
//

import SwiftUI

/// The utility-row prompt that changes with the viewer's turn (SPEC §5): "Pick a card" with nothing raised, then
/// a hint for the raised hand card (what it may take, or that it stays on the table) beside a Play button that
/// is enabled once the picked table cards are a legal capture, and a "Waiting for X" note otherwise.
struct ScopaModeBarView: View {
    @EnvironmentObject var game: ScopaManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 36

    @ViewBuilder
    var body: some View {
        switch game.phase {
        case .playPhase:
            if let card = game.selectedHandCard {
                HStack(spacing: 8) {
                    hint(for: card)
                    playButton
                }
            } else {
                hintText(Text("Pick a card", comment: "Scopa prompt shown on the player's turn before a hand card is raised"))
            }
        default:
            if showsWaitingHint {
                hintText(Text("Waiting for \(game.seatName(game.displayTable.actor ?? game.viewerSeat))…", comment: "Scopa note in the utility row while another seat is playing. %@ is that seat's name, e.g. Left Opponent"), opacity: 0.7)
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    private var showsWaitingHint: Bool {
        game.phase == .idlePhase && game.mySeat != nil && game.lobbyIsFull
    }

    // MARK: - Hint

    @ViewBuilder
    private func hint(for card: Card) -> some View {
        let value = scopaValue(card)
        let options = game.legalOptionsForSelection
        if game.selectionMustTrail {
            hintText(Text("No capture — it stays on the table", comment: "Scopa hint shown when the raised card matches nothing on the table and will be left there"))
        } else if !options.isEmpty && options.allSatisfy({ $0.count == 1 }) {
            hintText(Text("Take the \(value)", comment: "Scopa hint shown when the raised card must capture a table card of the same value. %lld is that value"))
        } else {
            hintText(Text("Take cards that add up to \(value)", comment: "Scopa hint shown when the raised card captures table cards that add up to its value. %lld is that value"))
        }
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

    private var playButton: some View {
        let canConfirm = game.isSelectionPlayable
        return Button(action: game.confirmPlay) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text("Play", comment: "Scopa button that plays the raised card with the picked table cards")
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
        .accessibilityLabel(Text("Play", comment: "Scopa VoiceOver label for the button that plays the raised card"))
        .accessibilityHint(Text("Plays the raised card.", comment: "Scopa VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text("Play", comment: "Scopa Voice Control input label"),
            Text("Confirm", comment: "Scopa Voice Control input label")
        ])
    }
}
