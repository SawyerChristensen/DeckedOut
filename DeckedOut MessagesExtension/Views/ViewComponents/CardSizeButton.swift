//
//  CardSizeButton.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 11/1/26.
//

import SwiftUI

/// The switch at the far end of a hand's button row: enlarges the cards — drawn (`CardFace`), the rank as big
/// as the corner will hold, in the deck's own suits — or shrinks them back to the painted fronts.
/// The pick is kept per deck (`CurrentTheme.drawsFronts(at:)`), so a deck that hasn't been flipped
/// deals its default: painted, or enlarged for a player whose text size is above the default.
/// Disabled, and dimmed, while a deck with no painted fronts (Tarot) is equipped, since its cards can
/// only be drawn. Styled to match the sort button in its row, so each
/// game passes the sizes its sort button uses.
struct CardSizeButton: View {
    /// The icon's point size: the sort button's.
    var iconSize: CGFloat
    /// Whether the icon is framed to a square of `iconSize`, as Gin's and Cribbage's sort icons are.
    var framesIcon = true
    /// The label's font with button shapes on: the sort button's.
    var labelFont: Font = .headline
    /// Whether the state ("Large"/"Small") is written beside the icon with button shapes on. Off where
    /// the buttons around it are icons alone even then, as Golf's rules button is.
    var showsLabel = true
    /// The padding around the button with button shapes on: the sort button's.
    var horizontalPadding: CGFloat = 10
    var verticalPadding: CGFloat = 10

    @ObservedObject private var theme = CurrentTheme.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes

    private var enlarged: Bool { theme.drawsFronts(at: dynamicTypeSize) }

    private var stateText: Text {
        enlarged
            ? Text("Large", comment: "The card size switch at the end of a hand's button row, as its label and VoiceOver value: the cards show big corner letters")
            : Text("Small", comment: "The card size switch at the end of a hand's button row, as its label and VoiceOver value: the cards show the deck's full artwork")
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            theme.setDrawsFronts(!enlarged, at: dynamicTypeSize)
        } label: {
            HStack {
                // Shows what a tap does: arrows in to shrink Large cards, arrows out to enlarge Small ones.
                Image(systemName: enlarged ? "arrow.up.right.and.arrow.down.left" : "arrow.down.left.and.arrow.up.right")
                    .font(.system(size: iconSize))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: framesIcon ? iconSize : nil, height: framesIcon ? iconSize : nil)

                if showButtonShapes && showsLabel {
                    stateText
                        .font(labelFont)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(.white.opacity(showButtonShapes ? 1.0 : 0.5))
            .padding(showButtonShapes ? EdgeInsets(top: verticalPadding, leading: horizontalPadding, bottom: verticalPadding, trailing: horizontalPadding) : EdgeInsets())
            .background(
                Group {
                    if showButtonShapes {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.ultraThinMaterial)
                    }
                }
            )
        }
        .buttonStyle(.plain)
        .disabled(!theme.canSwitchFronts)
        .opacity(theme.canSwitchFronts ? 1 : 0.4)
        .accessibilityLabel(Text("Card size", comment: "Voice Control label and input label for the switch at the end of a hand's button row that enlarges or shrinks the cards"))
        .accessibilityValue(stateText)
        .accessibilityHint(Text("Switches between big corner letters and the deck's full artwork.", comment: "VoiceOver hint for the card size switch at the end of a hand's button row"))
        .accessibilityInputLabels([
            Text("Card size", comment: "Voice Control label and input label for the switch at the end of a hand's button row that enlarges or shrinks the cards"),
            Text("Enlarge cards", comment: "Voice Control input label for the card size switch"),
            Text("Shrink cards", comment: "Voice Control input label for the card size switch")
        ])
    }
}
