//
//  WhotSuitPickerView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Five shape buttons shown above the hand while a raised Whot card is waiting for the shape it calls. Picking one
/// sets `pendingCalledSuit`, which enables the mode bar's Play button. `WhotGameView` only shows this while
/// `game.raisedCardNeedsShape`: a Whot played as a last card calls nothing.
struct WhotSuitPickerView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var scaledButtonSize: CGFloat = 44 // a full-size tap target: every Whot played with cards left goes through this row
    private var buttonSize: CGFloat { min(scaledButtonSize, 52) }
    private static let gap: CGFloat = 8 // between two discs; each answers taps halfway to the next, corners included

    var body: some View {
        HStack(spacing: Self.gap) {
            ForEach(WhotSuit.allCases, id: \.self) { suit in
                suitButton(suit)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// A disc no larger than `buttonSize`, and smaller when five of them wouldn't fit the row: the shape inside
    /// follows the disc's size.
    private func suitButton(_ suit: WhotSuit) -> some View {
        let isSelected = game.pendingCalledSuit == suit
        return Button(action: { game.chooseCalledSuit(suit) }) {
            Circle()
                .fill(isSelected ? Color.winYellow : Color.white.opacity(0.9))
                .overlay {
                    Image(systemName: suit.sfSymbolName)
                        .resizable()
                        .scaledToFit()
                        .fontWeight(.bold)
                        .foregroundStyle(isSelected ? .black : WhotCardFaceView.accentColor(for: suit))
                        .scaleEffect(0.5)
                }
                .overlay {
                    Circle()
                        .strokeBorder(Color.black.opacity(isSelected ? 0.85 : 0), lineWidth: 2) //the chosen one is marked by more than its colour
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: buttonSize, maxHeight: buttonSize)
                .padding(Self.gap / 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-Self.gap / 2)
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isSelected)
        .accessibilityLabel(Text(verbatim: suit.localizedName))
        .accessibilityHint(Text("Names this shape as the next card to match.", comment: "Whot VoiceOver hint for a suit-picker button, shown while a raised Whot card is waiting for its called suit"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityInputLabels([Text(verbatim: suit.localizedName)])
    }
}
