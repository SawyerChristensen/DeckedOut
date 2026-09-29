//
//  WhotSuitPickerView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// Five suit buttons shown above the hand while a raised Whot card is waiting for its called suit (SPEC §5).
/// Picking one sets `pendingCalledSuit`, which enables the mode bar's Play button; `WhotGameView` only shows this
/// while `game.selectedCard?.isWhot == true`.
struct WhotSuitPickerView: View {
    @EnvironmentObject var game: WhotManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled
    @ScaledMetric(relativeTo: .headline) private var buttonSize: CGFloat = 34

    var body: some View {
        HStack(spacing: 8) {
            ForEach(WhotSuit.allCases, id: \.self) { suit in
                suitButton(suit)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func suitButton(_ suit: WhotSuit) -> some View {
        let isSelected = game.pendingCalledSuit == suit
        return Button(action: { game.chooseCalledSuit(suit) }) {
            Image(systemName: suit.sfSymbolName)
                .font(.system(size: buttonSize * 0.48))
                .foregroundStyle(isSelected ? .black : WhotCardFaceView.accentColor(for: suit))
                .frame(width: buttonSize, height: buttonSize)
                .background(
                    Circle()
                        .fill(isSelected ? Color.winYellow : Color.white.opacity(0.9))
                )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15).speed(motionSpeed), value: isSelected)
        .accessibilityLabel(Text(verbatim: suit.localizedName))
        .accessibilityHint(Text("Names this shape as the next card to match.", comment: "Whot VoiceOver hint for a suit-picker button, shown while a raised Whot card is waiting for its called suit"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityInputLabels([Text(verbatim: suit.localizedName)])
    }
}
