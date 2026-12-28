//
//  CardSizeButton.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 11/1/26.
//

import SwiftUI

/// The switch at the far end of a hand's button row: enlarges the cards — drawn (`CardFace`), the rank as big
/// as the corner will hold, in the deck's own suits — or shrinks them back to the painted fronts.
/// The pick is kept per deck (`CurrentTheme.drawsFronts`), so a deck that hasn't been flipped deals
/// its cards enlarged.
/// Disabled, and dimmed, while a deck with no painted fronts is equipped, since its cards can
/// only be drawn. Styled to match the sort button in its row, so each
/// game passes the sizes its sort button uses.
struct CardSizeButton: View {
    /// The icon's point size: the sort button's.
    var iconSize: CGFloat
    /// Whether the icon is framed to a square of `iconSize`, as Gin's and Cribbage's sort icons are.
    var framesIcon = true
    /// The label's font with button shapes on: the sort button's.
    var labelFont: Font = .headline
    /// Whether the word ("Letters"/"Artwork") is written beside the icon with button shapes on. Off where
    /// the buttons around it are icons alone even then, as Golf's rules button is.
    var showsLabel = true
    /// The padding around the button with button shapes on: the sort button's.
    var horizontalPadding: CGFloat = 10
    var verticalPadding: CGFloat = 10

    @ObservedObject private var theme = CurrentTheme.shared
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes

    private var enlarged: Bool { theme.drawsFronts }

    /// How far the tap area reaches past the bare icon, for Apple's 44 points. (With button shapes on, the button
    /// is about that size already.) Only what answers the tap grows: the row lays out as if it weren't there.
    private var tapMargin: CGFloat { showButtonShapes ? 0 : max(0, (44 - iconSize) / 2) }

    private static var lettersText: Text {
        Text("Letters", comment: "The word for big corner letters (the rank and suit in each card's corner, not mail), on the card size switch and the theme picker's deck preview button")
    }

    private static var artworkText: Text {
        Text("Artwork", comment: "The word for a card's full artwork, on the card size switch and the theme picker's deck preview button")
    }

    /// What a tap does to cards that are `enlarged` or not: the label here and on the theme picker's preview.
    static func tapText(enlarged: Bool) -> Text {
        enlarged ? artworkText : lettersText
    }

    /// How the cards show now, for VoiceOver's value.
    private var stateText: Text { enlarged ? Self.lettersText : Self.artworkText }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            theme.setDrawsFronts(!enlarged)
        } label: {
            HStack {
                // Shows what a tap does: arrows in to shrink large cards, arrows out to enlarge small ones.
                Image(systemName: enlarged ? "arrow.up.right.and.arrow.down.left" : "arrow.down.left.and.arrow.up.right")
                    .font(.system(size: iconSize))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: framesIcon ? iconSize : nil, height: framesIcon ? iconSize : nil)

                if showButtonShapes && showsLabel {
                    Self.tapText(enlarged: enlarged)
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
            .sideButtonLabel()
            .padding(tapMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-tapMargin)
        .disabled(!theme.canSwitchFronts)
        .opacity(theme.canSwitchFronts ? 1 : 0.4)
        .accessibilityLabel(Text("Card size", comment: "Voice Control label and input label for the switch at the end of a hand's button row that enlarges or shrinks the cards"))
        .accessibilityValue(stateText)
        .accessibilityHint(Text("Switches between big corner letters and the deck's full artwork.", comment: "VoiceOver hint for the card size switch at the end of a hand's button row"))
        .accessibilityInputLabels([
            Text("Card size", comment: "Voice Control label and input label for the switch at the end of a hand's button row that enlarges or shrinks the cards"),
            Self.tapText(enlarged: enlarged),
            Text("Enlarge cards", comment: "Voice Control input label for the card size switch"),
            Text("Shrink cards", comment: "Voice Control input label for the card size switch")
        ])
    }
}
