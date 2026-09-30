//
//  YanivModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The utility-row prompt that changes with the viewer's turn (SPEC §5): "Pick cards to discard" plus a Yaniv!
/// button with nothing raised, a draw-source picker (Stock / Take first / Take last, whichever the current
/// `lastPlay` actually offers) plus a Play button once the raised cards form a valid combo, a rejection hint for
/// an invalid selection, and a "Waiting for X…" note the rest of the time the game is underway.
struct YanivModeBarView: View {
    @EnvironmentObject var game: YanivManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 36

    @ViewBuilder
    var body: some View {
        switch game.phase {
        case .playPhase where game.selectedCardIDs.isEmpty:
            HStack(spacing: 8) {
                hintText(Text("Pick cards to discard", comment: "Yaniv prompt shown on the player's turn before any hand card is raised"))
                yanivButton
            }
        case .playPhase where game.isSelectionValidCombo:
            HStack(spacing: 6) {
                ForEach(Array(sourceOptions.enumerated()), id: \.offset) { _, option in
                    sourceButton(option)
                }
                Spacer(minLength: 0)
                playButton
            }
        case .playPhase:
            hintText(Text("Not a valid combo", comment: "Yaniv hint shown when the raised cards don't form a single card, a matching-rank set, or a same-suit run"))
        default:
            if showsWaitingHint {
                hintText(Text("Waiting for \(game.seatName(game.displayTable.actor ?? game.viewerSeat))…", comment: "Yaniv note in the utility row while another seat is playing. %@ is that seat's name, e.g. Left Opponent"), opacity: 0.7)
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

    // MARK: - Yaniv call

    private var yanivButton: some View {
        let canCall = game.canCallYanivForViewer
        return Button(action: game.callYaniv) {
            Text("Yaniv!", comment: "Yaniv button that calls Yaniv, ending the round early once the viewer's hand is low enough")
                .font(.headline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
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
        }
        .buttonStyle(.plain)
        .disabled(!canCall)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: canCall)
        .accessibilityLabel(Text("Yaniv!", comment: "Yaniv button that calls Yaniv, ending the round early once the viewer's hand is low enough"))
        .accessibilityHint(Text("Calls Yaniv, ending the round.", comment: "Yaniv VoiceOver hint for the Yaniv! button"))
        .accessibilityInputLabels([
            Text("Yaniv", comment: "Yaniv Voice Control input label"),
            Text("Call Yaniv", comment: "Yaniv Voice Control input label")
        ])
    }

    // MARK: - Draw source

    /// `.stock` is always offered; the pickup ends are only offered when `pickupChoices` names a distinct card there.
    private var sourceOptions: [YanivDrawSource] {
        let choices = game.pickupChoices
        var options: [YanivDrawSource] = [.stock]
        if choices.first != nil { options.append(.pickupFirst) }
        if choices.last != nil { options.append(.pickupLast) }
        return options
    }

    private func sourceLabel(_ source: YanivDrawSource) -> String {
        switch source {
        case .stock:
            return String(localized: "Stock", comment: "Yaniv VoiceOver label for the face-down draw pile")
        case .pickupFirst:
            guard let card = game.pickupChoices.first else { return "" }
            return String(localized: "Take \(YanivManager.cardName(card))", comment: "Yaniv pickup button, e.g. 'Take Queen of Hearts'. %@ is the card's name")
        case .pickupLast:
            guard let card = game.pickupChoices.last else { return "" }
            return String(localized: "Take \(YanivManager.cardName(card))", comment: "Yaniv pickup button, e.g. 'Take Queen of Hearts'. %@ is the card's name")
        }
    }

    private func sourceButton(_ source: YanivDrawSource) -> some View {
        let isSelected = game.pendingSource == source
        return Button(action: { game.chooseDrawSource(source) }) {
            Text(sourceLabel(source))
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.white.opacity(isSelected ? 1.0 : 0.85))
                .padding(.horizontal, 8)
                .frame(minHeight: buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.green.opacity(0.35))
                            }
                        }
                )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isSelected)
        .accessibilityLabel(Text(sourceLabel(source)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Play

    private var playButton: some View {
        let canConfirm = game.pendingSource != nil
        return Button(action: game.confirmDiscard) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.headline)
                Text("Play", comment: "Yaniv button that plays the raised cards with the chosen draw source")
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
        .accessibilityLabel(Text("Play", comment: "Yaniv VoiceOver label for the button that plays the raised cards"))
        .accessibilityHint(Text("Plays the raised cards.", comment: "Yaniv VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text("Play", comment: "Yaniv Voice Control input label"),
            Text("Confirm", comment: "Yaniv Voice Control input label")
        ])
    }
}
