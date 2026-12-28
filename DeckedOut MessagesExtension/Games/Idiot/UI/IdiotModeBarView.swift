//
//  IdiotModeBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The utility-row prompt that changes with the viewer's turn (SPEC §5): a swap hint + Ready button during the
/// swap phase, a Play confirm (or a prominent Pick up button) during play, a blind-tap hint once the viewer's
/// hand and face-up cards are gone, and the rest of the time who the table is waiting for, that the viewer is
/// out, or that the game is over. Vändtia's play bar also offers a quieter Pick up, since taking the pile is
/// allowed even with a card to play; that one takes a second tap, so a stray touch can't take the pile.
///
/// The row is narrow, the words are long in some languages and the text grows, so everything here says how it gives
/// way: a button's word is what must be read, and a prompt makes room for it.
struct IdiotModeBarView: View {
    @EnvironmentObject var game: IdiotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let rowHeight: CGFloat // the row it sits in, which doesn't grow: two lines have to fit it

    @ScaledMetric(relativeTo: .headline) private var scaledButtonHeight: CGFloat = 36
    private var buttonHeight: CGFloat { min(scaledButtonHeight, 44) }
    @ScaledMetric(relativeTo: .headline) private var headlineSize: CGFloat = 17
    /// The headline's size, held to what leaves room for two lines of it in a button.
    private var twoLineSize: CGFloat { min(headlineSize, (rowHeight - 6) / 2.4) }

    @ViewBuilder
    var body: some View {
        switch game.phase {
        case .swapPhase:
            swapBar
        case .playPhase where game.canPlayBlind:
            hint(IdiotManager.blindPromptText)
        case .playPhase where game.mustPickUp:
            pickUpBar
        case .playPhase:
            playBar
        case .idlePhase, .gameEndPhase:
            idleStatus
        case .animationPhase:
            if game.isWatching {
                watcherStatus
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Fitting the row

    /// How a button writes its label, from the most room to the least.
    private enum LabelForm {
        case full     // with its checkmark
        case plain    // the words alone
        case twoLines // the words over two lines, and only then any smaller
    }

    /// A prompt beside the button that answers it. The prompt wraps first, then the button drops its checkmark, then
    /// the prompt gets smaller, and where it still can't be read in the row the button has the row to itself: the word
    /// on it is what the turn needs, and the cards it is about are lit.
    /// (Fitted by height: a prompt squeezed too narrow takes more lines than the row holds.)
    /// `keepsPrompt` is for one that says something nothing else on the table does: rather than going, it stops growing.
    @ViewBuilder
    private func promptRow(_ prompt: String, buttonLeads: Bool = false, keepsPrompt: Bool = false, button: @escaping (LabelForm) -> some View) -> some View {
        ViewThatFits(in: .vertical) {
            promptRow(prompt, size: .subheadline, buttonLeads: buttonLeads, button: button(.full))
            promptRow(prompt, size: .subheadline, buttonLeads: buttonLeads, button: button(.plain))
            promptRow(prompt, size: .footnote, buttonLeads: buttonLeads, button: button(.plain))
            promptRow(prompt, size: .caption2, buttonLeads: buttonLeads, button: button(.plain))
            if keepsPrompt {
                promptRow(prompt, size: .caption, buttonLeads: buttonLeads, button: button(.plain), limit: .xLarge)
                promptRow(prompt, size: .caption2, buttonLeads: buttonLeads, button: button(.plain), limit: .large)
            }
            loneButton(button)
                .frame(maxWidth: .infinity, alignment: buttonLeads ? .leading : .trailing)
        }
    }

    private func promptRow(_ prompt: String, size: Font.TextStyle, buttonLeads: Bool, button: some View, limit: DynamicTypeSize = .accessibility5) -> some View {
        HStack(spacing: 8) {
            if buttonLeads { button.fixedSize() }
            wrappedPrompt(prompt, size: size)
                .dynamicTypeSize(...limit)
            if !buttonLeads { button.fixedSize() }
        }
    }

    /// A button with the row to itself.
    private func loneButton(_ button: (LabelForm) -> some View) -> some View {
        ViewThatFits(in: .horizontal) {
            button(.full)
            button(.plain)
            button(.twoLines)
        }
    }

    /// A prompt that takes the lines it needs, for `ViewThatFits` to count.
    private func wrappedPrompt(_ text: String, size: Font.TextStyle, dimmed: Bool = false) -> some View {
        Text(verbatim: text)
            .font(.system(size, weight: .semibold))
            .foregroundStyle(.white.opacity(dimmed ? 0.7 : 0.85))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A button's words, drawn 36 pt high at the default text size as they always were.
    private func buttonLabel(_ text: Text, form: LabelForm, tint: Color?, opacity: Double = 1) -> some View {
        HStack(spacing: 6) {
            if form == .full {
                Image(systemName: "checkmark")
                    .font(.headline)
            }
            Group {
                if form == .twoLines {
                    text
                        .font(.system(size: twoLineSize, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                } else {
                    text
                        .font(.headline)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
            }
        }
        .foregroundStyle(.white.opacity(opacity))
        .padding(.horizontal, form == .twoLines ? 8 : 12)
        .frame(minHeight: buttonHeight)
        .background(barButtonBackground(tint: tint))
        .barTapTarget()
    }

    private func barButtonBackground(tint: Color?) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                if let tint {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tint)
                }
            }
    }

    // MARK: - Swap

    private var swapBar: some View {
        promptRow(IdiotManager.swapPromptText, keepsPrompt: true) { readyButton($0) }
    }

    private func readyButton(_ form: LabelForm) -> some View {
        Button(action: game.ready) {
            buttonLabel(Text(verbatim: IdiotManager.readyText), form: form, tint: Color.green.opacity(0.35))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: IdiotManager.readyText))
        .accessibilityHint(Text("Ends your swap turn.", comment: "Idiot VoiceOver hint for the Ready button"))
        .accessibilityInputLabels([
            Text("Ready", comment: "Idiot Voice Control input label"),
            Text("Done", comment: "Idiot Voice Control input label")
        ])
    }

    // MARK: - Play

    /// Until a card is raised the bar only says whose turn it is; then Play appears, saying how many cards it plays.
    /// Vändtia's Pick up sits beside either. Where Play and Pick up don't fit side by side as written (long words,
    /// large text), Play drops its checkmark, and then both write their words over two lines.
    @ViewBuilder
    private var playBar: some View {
        if game.selectedCards.isEmpty {
            if game.isPickUpArmed { // a question of its own, with its price: nothing beside it
                loneButton { pickUpChoiceButton($0) }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if game.canPickUp {
                promptRow(IdiotManager.yourTurnText, buttonLeads: true) { pickUpChoiceButton($0) }
            } else {
                hint(IdiotManager.yourTurnText)
            }
        } else if game.canPickUp {
            ViewThatFits(in: .horizontal) {
                choiceRow(.full)
                choiceRow(.plain)
                choiceRow(.twoLines)
            }
        } else {
            loneButton { confirmPlayButton($0) }
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func choiceRow(_ form: LabelForm) -> some View {
        HStack(spacing: 8) {
            pickUpChoiceButton(form)
            Spacer(minLength: 0)
            confirmPlayButton(form)
        }
    }

    private func confirmPlayButton(_ form: LabelForm) -> some View {
        let count = game.selectedCards.count
        // The count is part of the key, so the catalog can hold "Play 1 card" beside "Play 3 cards".
        let label = Text("Play \(count) cards", comment: "Idiot button that plays the raised cards. %lld is how many cards are raised")
        return Button(action: game.confirmSelection) {
            buttonLabel(label, form: form, tint: Color.green.opacity(0.35))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint(Text("Plays the raised cards.", comment: "Idiot VoiceOver hint for the Play button"))
        .accessibilityInputLabels([
            Text(IdiotManager.playLabel),
            Text("Confirm", comment: "Idiot Voice Control input label")
        ])
    }

    // MARK: - Pick up

    private var pickUpBar: some View {
        loneButton { pickUpButton($0 == .full ? .plain : $0) } //a red button: a checkmark would read as consent
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func pickUpButton(_ form: LabelForm) -> some View {
        Button(action: game.pickUp) {
            buttonLabel(Text(verbatim: IdiotManager.pickUpPileText), form: form, tint: Color.lossRed.opacity(0.45))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: IdiotManager.pickUpPileText))
        .accessibilityValue(Text(verbatim: IdiotManager.cardCountText(game.displayTable.pile.count)))
        .accessibilityInputLabels(pickUpInputLabels)
    }

    /// Vändtia only: taking the pile by choice, next to Play. Quieter than the forced `pickUpButton`, and in two
    /// taps: the first turns it into the full "Pick up the pile" with what that costs, the second takes the pile.
    private func pickUpChoiceButton(_ form: LabelForm) -> some View {
        let isArmed = game.isPickUpArmed
        return Button(action: game.pickUp) {
            if isArmed {
                VStack(spacing: 0) {
                    Text(verbatim: IdiotManager.pickUpPileText)
                        .font(.caption.weight(.bold))
                    Text(verbatim: IdiotManager.cardCountText(game.displayTable.pile.count))
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(form == .twoLines ? 0.6 : 1)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(minHeight: buttonHeight)
                .background(barButtonBackground(tint: Color.lossRed.opacity(0.45)))
                .barTapTarget()
            } else {
                buttonLabel(Text("Pick up", comment: "Vändtia (Swedish Idiot) button that takes the whole pile into the hand instead of playing, even though a play is possible"),
                            form: form == .full ? .plain : form, tint: nil, opacity: 0.85)
            }
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: isArmed)
        .accessibilityLabel(Text(verbatim: isArmed ? IdiotManager.confirmPickUpText : IdiotManager.pickUpPileText))
        .accessibilityValue(Text(verbatim: IdiotManager.cardCountText(game.displayTable.pile.count)))
        .accessibilityHint(Text("Takes the whole pile into your hand instead of playing.", comment: "Vändtia (Swedish Idiot) VoiceOver hint for the button that picks up the pile by choice"))
        .accessibilityAddTraits(isArmed ? .isSelected : [])
        .accessibilityInputLabels(pickUpInputLabels)
    }

    private var pickUpInputLabels: [Text] {
        [
            Text("Pick up", comment: "Idiot Voice Control input label"),
            Text("Pick up the pile", comment: "Idiot Voice Control input label")
        ]
    }

    // MARK: - Not the viewer's turn

    /// Who the table is waiting for; for a player who has gone out, that they made it and where they placed; and
    /// once it is all over, for someone watching, that it is (the players have the win screen, which says it). In a
    /// two-person chat the waiting pill over the table names the one other player, so the row doesn't say it again.
    @ViewBuilder
    private var idleStatus: some View {
        if !game.lobbyIsFull || game.hasTableNotice || (game.phase == .gameEndPhase && !game.isWatching) {
            Spacer(minLength: 0)
        } else if game.phase == .gameEndPhase {
            hint(String(localized: "Game over!", comment: "Idiot note in the utility row once the game has ended"), dimmed: true)
        } else if game.isWatching {
            watcherStatus
        } else if let seat = game.mySeat, let place = game.placeLabel(forSeat: seat) {
            // Their place is on the badge over their empty stacks, right below.
            Text(verbatim: IdiotManager.madeItOutText)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(Color.winYellow)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Text(verbatim: IdiotManager.labeled(IdiotManager.madeItOutText, place)))
        } else if !game.is1v1, let waiting = game.waitingStatus {
            hint(waiting, dimmed: true)
        } else {
            Spacer(minLength: 0)
        }
    }

    /// Someone in the chat with no seat. They have no prompt and no button, so the badge that says so stands in the
    /// room those leave, over nobody's cards; beside it, where both fit, the seat the table waits for (which that
    /// seat's ring says too). It stays put while cards move, when the row also holds Skip.
    @ViewBuilder
    private var watcherStatus: some View {
        if game.hasTableNotice {
            Spacer(minLength: 0)
        } else {
            ViewThatFits(in: .vertical) {
                if game.phase == .idlePhase, let waiting = game.waitingStatus {
                    HStack(spacing: 10) {
                        WatchingBadge()
                        wrappedPrompt(waiting, size: .subheadline, dimmed: true)
                    }
                    HStack(spacing: 10) {
                        WatchingBadge()
                        wrappedPrompt(waiting, size: .footnote, dimmed: true)
                    }
                    HStack(spacing: 10) {
                        WatchingBadge()
                            .dynamicTypeSize(.large)
                        wrappedPrompt(waiting, size: .footnote, dimmed: true)
                            .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    WatchingBadge()
                    WatchingBadge()
                        .dynamicTypeSize(.large)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func hint(_ text: String, dimmed: Bool = false) -> some View {
        Text(verbatim: text)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.white.opacity(dimmed ? 0.7 : 0.85))
            .lineLimit(2)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    /// A bar button is drawn lower than a finger needs: what answers the tap is 44 pt, the row's own height.
    func barTapTarget() -> some View {
        frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }
}
