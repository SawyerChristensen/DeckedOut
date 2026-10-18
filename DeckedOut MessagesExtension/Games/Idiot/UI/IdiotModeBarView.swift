//
//  IdiotModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The utility-row prompt that changes with the viewer's turn (SPEC §5): a swap hint + Ready button during the
/// swap phase, a Play confirm (or a prominent Pick up button) during play, a blind-tap hint once the viewer's
/// hand and face-up cards are gone, and a "Waiting for X" note the rest of the time the game is underway.
/// Vändtia's play bar also offers a quieter Pick up, since taking the pile is allowed even with a card to play.
struct IdiotModeBarView: View {
    @EnvironmentObject var game: IdiotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 36

    @ViewBuilder
    var body: some View {
        switch game.phase {
        case .swapPhase:
            swapBar
        case .playPhase where game.canPlayBlind:
            blindHint
        case .playPhase where game.mustPickUp:
            pickUpBar
        case .playPhase:
            playBar
        default:
            if showsWaitingHint {
                waitingHint
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    private var showsWaitingHint: Bool {
        game.phase == .idlePhase && game.mySeat != nil && game.lobbyIsFull
    }

    // MARK: - Swap

    private var swapBar: some View {
        HStack(spacing: 8) {
            Text("Swap cards, then Ready", comment: "Idiot prompt shown to the seat swapping hand cards with face-up cards before play begins")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            readyButton
        }
    }

    private var readyButton: some View {
        Button(action: game.ready) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text("Ready", comment: "Idiot button that ends a seat's swap turn")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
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
        .accessibilityLabel(Text("Ready", comment: "Idiot button that ends a seat's swap turn"))
        .accessibilityHint(Text("Ends your swap turn.", comment: "Idiot VoiceOver hint for the Ready button"))
        .accessibilityInputLabels([
            Text("Ready", comment: "Idiot Voice Control input label"),
            Text("Done", comment: "Idiot Voice Control input label")
        ])
    }

    // MARK: - Play

    private var playBar: some View {
        HStack(spacing: 8) {
            if game.canPickUp {
                pickUpChoiceButton
            }
            Spacer(minLength: 0)
            confirmPlayButton
        }
    }

    private var confirmPlayButton: some View {
        let count = game.selectedCards.count
        let canConfirm = count > 0
        return Button(action: game.confirmSelection) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text("Play \(count) cards", comment: "Idiot button that plays the raised cards. %lld is how many cards are raised")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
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
        .accessibilityLabel(Text("Play \(count) cards", comment: "Idiot VoiceOver label for the button that plays the raised cards. %lld is how many cards are raised"))
        .accessibilityHint(Text("Plays the raised cards.", comment: "Idiot VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text("Play", comment: "Idiot Voice Control input label"),
            Text("Confirm", comment: "Idiot Voice Control input label")
        ])
    }

    // MARK: - Pick up

    private var pickUpBar: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            pickUpButton
        }
    }

    private var pickUpButton: some View {
        Button(action: game.pickUp) {
            Text("Pick up the pile", comment: "Idiot button shown when the seat has no legal play and must take the whole pile into its hand")
                .font(.headline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.lossRed.opacity(0.45))
                        }
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Pick up the pile", comment: "Idiot button shown when the seat has no legal play and must take the whole pile into its hand"))
        .accessibilityInputLabels([
            Text("Pick up", comment: "Idiot Voice Control input label"),
            Text("Pick up the pile", comment: "Idiot Voice Control input label")
        ])
    }

    /// Vändtia only: taking the pile by choice, next to Play. Quieter than the forced `pickUpButton`.
    private var pickUpChoiceButton: some View {
        Button(action: game.pickUp) {
            Text("Pick up", comment: "Vändtia (Swedish Idiot) button that takes the whole pile into the hand instead of playing, even though a play is possible")
                .font(.headline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .frame(minHeight: buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Pick up the pile", comment: "Idiot button shown when the seat has no legal play and must take the whole pile into its hand"))
        .accessibilityHint(Text("Takes the whole pile into your hand instead of playing.", comment: "Vändtia (Swedish Idiot) VoiceOver hint for the button that picks up the pile by choice"))
        .accessibilityInputLabels([
            Text("Pick up", comment: "Idiot Voice Control input label"),
            Text("Pick up the pile", comment: "Idiot Voice Control input label")
        ])
    }

    // MARK: - Blind

    private var blindHint: some View {
        Text("Tap a face-down card", comment: "Idiot prompt shown once the seat's hand and face-up cards are gone and it must play a face-down card blind")
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(0.85))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Waiting

    private var waitingHint: some View {
        Text("Waiting for \(game.seatName(game.displayTable.actor ?? game.viewerSeat))…", comment: "Idiot note in the utility row while another seat is swapping or playing. %@ is that seat's name, e.g. Left Opponent")
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(0.7))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
