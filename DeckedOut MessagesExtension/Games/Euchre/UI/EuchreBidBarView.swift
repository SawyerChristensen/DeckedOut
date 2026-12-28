//
//  EuchreBidBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The bidding buttons that take the utility row's place during `.biddingPhase`: Pass, then either "Order up"
/// (round 1; "Pick it up" for the dealer, whose own hand the card goes to) or the three other suits (round 2).
/// What is being asked, and the "Go alone" toggle, sit just above it in `EuchreBidPromptView`: one row can't hold
/// all of it in most languages.
struct EuchreBidBarView: View {
    @EnvironmentObject var game: EuchreManager
    @ScaledMetric(relativeTo: .headline) private var scaledButtonHeight: CGFloat = 36
    private var buttonHeight: CGFloat { min(scaledButtonHeight, 44) } //the utility row is 44 points tall

    private var calls: [Suit] { game.displayTable.legalCalls(forSeat: game.viewerSeat) }
    private var isRoundOne: Bool { game.displayTable.phase == .biddingRound1 }

    var body: some View {
        // Full-size buttons where they fit. Where they don't (a long word for "Pass" beside three suits, large
        // text, Button Shapes), a tighter row whose words may shrink: nothing is cut off and nothing leaves the row.
        ViewThatFits(in: .horizontal) {
            bar(isCompact: false)
            bar(isCompact: true)
        }
    }

    private func spacing(isCompact: Bool) -> CGFloat { isCompact ? 4 : 6 }

    private func bar(isCompact: Bool) -> some View {
        HStack(spacing: spacing(isCompact: isCompact)) {
            passButton(isCompact: isCompact)
            ForEach(calls, id: \.self) { suit in
                callButton(suit, isCompact: isCompact)
            }
            Spacer(minLength: 0)
        }
    }

    private func passButton(isCompact: Bool) -> some View {
        barButton(action: game.pass, isCompact: isCompact) {
            Text(EuchreManager.passLabel)
                .font(.headline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(isCompact ? 0.6 : 1)
        }
        .layoutPriority(2) //the one button that is always there is the last to give way
        .accessibilityLabel(Text(EuchreManager.passLabel))
        .accessibilityInputLabels([
            Text(EuchreManager.passLabel),
            Text("No", comment: "Euchre Voice Control input label")
        ])
        .accessibilityShowsLargeContentViewer { Text(EuchreManager.passLabel) }
    }

    private func callButton(_ suit: Suit, isCompact: Bool) -> some View {
        let spokenLabel = isRoundOne
            ? (game.isDealer
                ? Text(verbatim: EuchreManager.labeled(game.roundOneCallText, suit.localizedName))
                : Text("Order up \(suit.localizedName)", comment: "Euchre VoiceOver label for the round 1 button. %@ is the up-card's suit"))
            : Text("Name \(suit.localizedName)", comment: "Euchre VoiceOver label for a round 2 button that names this suit as trump. %@ is the suit")

        return barButton(action: { game.call(suit) }, isProminent: true, isCompact: isCompact) {
            HStack(spacing: 4) {
                if isRoundOne {
                    Text(verbatim: game.roundOneCallText)
                        .font(.headline)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Image(systemName: suit.sfSymbolName)
                    .font(.headline)
                    .foregroundStyle(suit == .hearts || suit == .diamonds ? Color.lossRed : Color.black)
                    .padding(3)
                    .background(Circle().fill(.white.opacity(0.9)))
            }
        }
        .layoutPriority(1)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint(Text("Makes this suit trump.", comment: "Euchre VoiceOver hint for a button that names trump"))
        .accessibilityInputLabels(isRoundOne
            ? [Text(verbatim: game.roundOneCallText),
               Text("Order up", comment: "Euchre round 1 button that makes the up-card's suit trump and gives the dealer the card"),
               Text("Order it up", comment: "Euchre Voice Control input label"),
               Text(verbatim: suit.localizedName)]
            : [Text(verbatim: suit.localizedName)])
        .accessibilityShowsLargeContentViewer { spokenLabel }
    }

    private func barButton<Label: View>(action: @escaping () -> Void, isProminent: Bool = false, isCompact: Bool, @ViewBuilder label: @escaping () -> Label) -> some View {
        // Neighbours share the gap between them, so no two targets overlap and each is 44 points wide with its half on either side.
        let gap = spacing(isCompact: isCompact)
        let room = EuchreTapRoom.beside(buttonHeight)
        return EuchreButton(room: EdgeInsets(top: room, leading: gap / 2, bottom: room, trailing: gap / 2), action: action) {
            label()
                .foregroundStyle(.white)
                .padding(.horizontal, isCompact ? 6 : 10)
                .frame(minWidth: 44 - gap, minHeight: buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay {
                            if isProminent {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.green.opacity(0.35))
                            }
                        }
                )
        }
    }
}

/// The line above the bid bar, over the empty near side of the table: what the bid is asking on the left, and the
/// "Go alone" toggle, which rides along with whichever call is made, on the right. The kitty lies between the two.
struct EuchreBidPromptView: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    static let toggleHeight: CGFloat = 32 // at the default text size, and where it stops growing
    static let toggleHeightLimit: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var scaledToggleHeight = Self.toggleHeight
    private var toggleHeight: CGFloat { min(scaledToggleHeight, Self.toggleHeightLimit) }

    let promptWidth: CGFloat // as far as the prompt may reach before it would run under the kitty

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Text(verbatim: game.bidPrompt ?? "")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: promptWidth, minHeight: toggleHeight, alignment: .leading)
            Spacer(minLength: 0)
            aloneToggle
        }
    }

    private var aloneToggle: some View {
        let isOn = game.pendingAlone
        // The bid bar's own targets begin 4 points below: the rest of the room this one needs is over the empty table.
        let room = 2 * EuchreTapRoom.beside(toggleHeight)
        let below = min(room, 4)
        return EuchreButton(room: EdgeInsets(top: room - below, leading: 0, bottom: below, trailing: 0), action: game.toggleAlone) {
            HStack(spacing: 5) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                Text("Go alone", comment: "Euchre toggle: the caller plays without their partner for a bigger score")
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(isOn ? 1.0 : 0.8))
            .padding(.horizontal, 10)
            .frame(minHeight: toggleHeight)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        if isOn {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.green.opacity(0.35))
                        }
                    }
            )
        }
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isOn)
        .accessibilityLabel(Text("Go alone", comment: "Euchre toggle: the caller plays without their partner for a bigger score"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(Text("Applies to your next call.", comment: "Euchre VoiceOver hint for the go alone toggle"))
        .accessibilityInputLabels([
            Text("Go alone", comment: "Euchre Voice Control input label"),
            Text("Alone", comment: "Euchre Voice Control input label")
        ])
        .accessibilityShowsLargeContentViewer { Text("Go alone", comment: "Euchre toggle: the caller plays without their partner for a bigger score") }
    }
}
