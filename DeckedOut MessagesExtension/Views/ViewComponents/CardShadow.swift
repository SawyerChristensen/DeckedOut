//
//  CardShadow.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/28/26.
//

import SwiftUI

/// The shadow under a card of the menu's hand or a bubble's, for the card's `background`: straight down the screen,
/// however the card leans in the fan and however far it's turned over.
///
/// It's a picture, blurred once and shared by every card. A `.shadow` is blurred again whenever the card in it
/// changes, and while the hand turns over that's every card on every frame. This only turns with its card, which
/// costs no more than drawing the card.
struct CardShadow: View {
    let cardHeight: CGFloat
    /// How far the card is turned about its upright axis, in degrees, as its own `rotation3DEffect` has it.
    var turn: Double = 0
    /// How far whatever holds the card will rotate it on screen, in degrees. The shadow is rotated along with the
    /// card, so its way down is turned back by as much.
    var lean: Double = 0
    /// A little darker, for a bubble's cards: they're small, and the caption hides their feet, where most of a shadow
    /// falls. It also fades as its card turns sideways, since some of a bubble's cards stay that way for seconds.
    var isInBubble = false

    var body: some View {
        let down = Angle.degrees(lean).radians
        let drop = cardHeight * Self.drop
        Image(uiImage: isInBubble ? Self.bubblePicture : Self.menuPicture)
            .resizable()
            .padding(-cardHeight * Self.margin)
            .frame(width: cardHeight * 0.7, height: cardHeight)
            .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0))
            .modifier(SidewaysFade(turn: isInBubble ? turn : 0))
            .offset(x: sin(down) * drop, y: cos(down) * drop)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // Everything is in card heights, so the shadow is the same one at any size.

    /// How far below its card the shadow falls.
    private static let drop: CGFloat = 0.04
    /// The room for the blur on each side of the card.
    private static let margin: CGFloat = 0.16
    private static let cornerRadius: CGFloat = 0.075

    private static let menuPicture = picture(tight: 0.15, wide: 0.20, tightBlur: 0.03)
    private static let bubblePicture = picture(tight: 0.25, wide: 0.33, tightBlur: 0.024)

    /// Two blurs in the one picture: a tight one that draws the card's edge on the one under it, and a wide one
    /// that lifts it off the felt. Each as dark as it's given.
    private static func picture(tight: CGFloat, wide: CGFloat, tightBlur: CGFloat) -> UIImage {
        let height: CGFloat = 200 //the hand's cards at rest; a blur is as smooth stretched
        let card = CGRect(x: height * margin, y: height * margin, width: height * 0.7, height: height)
        let size = CGSize(width: card.maxX + card.minX, height: card.maxY + card.minY)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            // Only the shadow is wanted, so the card that casts it is drawn outside the picture.
            let outline = UIBezierPath(roundedRect: card.offsetBy(dx: -size.width * 2, dy: 0), cornerRadius: height * cornerRadius)
            for blur in [(radius: tightBlur, opacity: tight), (radius: 0.14, opacity: wide)] {
                context.cgContext.setShadow(offset: CGSize(width: size.width * 2, height: 0), blur: height * blur.radius,
                                            color: UIColor.black.withAlphaComponent(blur.opacity).cgColor)
                outline.fill()
            }
        }
    }
}

/// As faint as its card is narrow: nothing is left of the shadow once the card is edge-on.
private struct SidewaysFade: AnimatableModifier {
    var turn: Double

    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(abs(cos(Angle.degrees(turn).radians)))
    }
}
