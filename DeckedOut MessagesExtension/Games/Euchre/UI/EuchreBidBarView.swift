//
//  EuchreBidBarView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/20/26.
//

import SwiftUI

/// The bidding prompt that takes the utility row's place during `.biddingPhase`: Pass, then either "Order up" (round 1)
/// or the three other suits (round 2), with a "Go alone" toggle that rides along with whichever call is made.
struct EuchreBidBarView: View {
    @EnvironmentObject var game: EuchreManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonHeight: CGFloat = 36

    private var calls: [Suit] { game.displayTable.legalCalls(forSeat: game.viewerSeat) }
    private var isRoundOne: Bool { game.displayTable.phase == .biddingRound1 }

    var body: some View {
        HStack(spacing: 6) {
            barButton(action: game.pass) {
                Text("Pass", comment: "Euchre button to decline to name trump")
                    .font(.headline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .accessibilityLabel(Text("Pass", comment: "Euchre button to decline to name trump"))
            .accessibilityInputLabels([
                Text("Pass", comment: "Euchre Voice Control input label"),
                Text("No", comment: "Euchre Voice Control input label")
            ])

            ForEach(calls, id: \.self) { suit in
                callButton(suit)
            }

            Spacer(minLength: 0)
            aloneToggle
        }
    }

    private func callButton(_ suit: Suit) -> some View {
        barButton(action: { game.call(suit) }, isProminent: true) {
            HStack(spacing: 4) {
                if isRoundOne {
                    Text("Order up", comment: "Euchre round 1 button that makes the up-card's suit trump and gives the dealer the card")
                        .font(.headline)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Image(systemName: suit.sfSymbolName)
                    .font(.headline)
                    .foregroundStyle(suit == .hearts || suit == .diamonds ? Color.lossRed : Color.black)
                    .padding(3)
                    .background(Circle().fill(.white.opacity(0.9)))
            }
        }
        .accessibilityLabel(isRoundOne
            ? Text("Order up \(suit.localizedName)", comment: "Euchre VoiceOver label for the round 1 button. %@ is the up-card's suit")
            : Text("Name \(suit.localizedName)", comment: "Euchre VoiceOver label for a round 2 button that names this suit as trump. %@ is the suit"))
        .accessibilityHint(Text("Makes this suit trump.", comment: "Euchre VoiceOver hint for a button that names trump"))
        .accessibilityInputLabels(isRoundOne
            ? [Text("Order up", comment: "Euchre round 1 button that makes the up-card's suit trump and gives the dealer the card"),
               Text("Order it up", comment: "Euchre Voice Control input label"),
               Text(verbatim: suit.localizedName)]
            : [Text(verbatim: suit.localizedName)])
    }

    private var aloneToggle: some View {
        let isOn = game.pendingAlone
        return Button(action: { game.pendingAlone.toggle() }) {
            Text("Go alone", comment: "Euchre toggle: the caller plays without their partner for a bigger score")
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.white.opacity(isOn ? 1.0 : 0.75))
                .padding(.horizontal, 10)
                .frame(minHeight: buttonHeight)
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
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isOn)
        .accessibilityLabel(Text("Go alone", comment: "Euchre toggle: the caller plays without their partner for a bigger score"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(Text("Applies to your next call.", comment: "Euchre VoiceOver hint for the go alone toggle"))
        .accessibilityInputLabels([
            Text("Go alone", comment: "Euchre Voice Control input label"),
            Text("Alone", comment: "Euchre Voice Control input label")
        ])
    }

    private func barButton<Label: View>(action: @escaping () -> Void, isProminent: Bool = false, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label()
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(minHeight: buttonHeight)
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
        .buttonStyle(.plain)
    }
}
