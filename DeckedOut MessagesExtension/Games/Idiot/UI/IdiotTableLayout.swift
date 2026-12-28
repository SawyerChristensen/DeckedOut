//
//  IdiotTableLayout.swift
//  DeckedOut
//
//  How tall the Idiot table's page is, added up from its views' own sizes, and the card scale that makes it fit
//  the expanded extension. CoreGraphics only, so the sums can be run without the views.
//

import CoreGraphics

/// The page doesn't scroll, so a five-seat table has to fit the smallest page there is: 375 x 790 points, which the
/// host draws smaller where the sheet is (`MessagesViewController.tableDesignSize`). The cards are multiplied by one
/// scale; the seat names, the pile's label, the paddings and the button row are not (and grow with the text
/// size), so the scale comes from what those leave over, not from the page as a whole.
enum IdiotTableLayout {
    // Card heights at full size, each multiplied by the scale.
    static let handCard: CGFloat = 130
    static let viewerStackCard: CGFloat = 90
    static let tableCard: CGFloat = 84       // the stock and the pile
    static let plateStackCard: CGFloat = 87  // an opponent's 3+3 stack
    static let plateFanCard: CGFloat = 45    // an opponent's hand of backs
    static let watchedFanCard: CGFloat = 90  // the bottom seat's hand of backs, for someone watching

    /// A 3+3 stack's width for each point of its card height: three cards and the two gaps between them.
    static let stackWidthPerCardHeight: CGFloat = 0.7 * 3 + 0.7 * 0.18 * 2
    /// And its height: a card, and the lift of the cards that cover it.
    static let stackHeightPerCardHeight: CGFloat = 1.24

    static let fanHeadroom: CGFloat = 14     // a fan of backs' frame above its card height
    static let handHeadroom: CGFloat = 24    // the hand's frame above its card height: the arc, and a raised card
    static let plateRowSpacing: CGFloat = 10 // between a five-seat table's two rows of plates; scales with the cards
    static let plateSidePadding: CGFloat = 8 // each side of a plate's stack
    static let ringDrop: CGFloat = 3         // how far the to-act ring runs under a seat's lowest card, into the space below the seat

    /// The cards never get smaller than this. No page comes near it: on the smallest, five seats at the largest text
    /// still get 0.84.
    static let minimumScale: CGFloat = 0.6

    /// The page's height at `scale`, all of it in one column.
    /// - opponents: the other seats, 1 to 4; four take two rows of plates.
    /// - isSeated: false for someone watching, whose bottom seat is a named plate with a fan of backs.
    /// - labelHeight: one line of the seat names' and the pile label's text.
    static func height(scale: CGFloat, width: CGFloat, opponents: Int, isSeated: Bool, labelHeight: CGFloat, utilityRowHeight: CGFloat) -> CGFloat {
        seatsHeight(scale: scale, width: width, opponents: opponents, rows: opponents <= 3 ? 1 : 2, labelHeight: labelHeight)
            + pileHeight(scale: scale, labelHeight: labelHeight) + utilityRowHeight
            + ownHeight(scale: scale, isSeated: isSeated, labelHeight: labelHeight)
    }

    /// The other seats' part of it (IdiotOpponentsView), under its padding.
    static func seatsHeight(scale: CGFloat, width: CGFloat, opponents: Int, rows: CGFloat, labelHeight: CGFloat) -> CGFloat {
        let across = max(opponents, 1) / Int(rows)
        let plateWidth = width / CGFloat(across)
        let nameRow = labelHeight + 2 // the glyph stands a little taller than the name beside it
        let plateName = across > 2 ? nameRow + labelHeight : nameRow // three across, a name can take a second line
        // A plate: its top padding, the fan, the name and the stack, 4 apart. The stack stops
        // growing where it is as wide as its plate.
        let plateStack = min(plateStackCard * scale, (plateWidth - 2 * plateSidePadding) / stackWidthPerCardHeight)
        let plate = 4 + plateFanCard * scale + fanHeadroom + 4 + plateName + 4 + plateStack * stackHeightPerCardHeight
        return 8 + rows * plate + (rows - 1) * plateRowSpacing * scale // under 8 of top padding
    }

    /// The table centre (IdiotTableView): the pile's card with its label under it, and a spacer of at least 4 either side.
    static func pileHeight(scale: CGFloat, labelHeight: CGFloat) -> CGFloat {
        4 + tableCard * scale + 4 + labelHeight + 4
    }

    /// The viewer's own cards (IdiotGameView.playerZone): the stack, then the hand, over 12 of bottom padding.
    static func ownHeight(scale: CGFloat, isSeated: Bool, labelHeight: CGFloat) -> CGFloat {
        let nameRow = labelHeight + 2
        let viewerStack = viewerStackCard * scale * stackHeightPerCardHeight
        let bottom: CGFloat
        if isSeated {
            bottom = viewerStack + 6 + handCard * scale + handHeadroom
        } else {
            bottom = 4 + viewerStack + 6 + nameRow + 6 + watchedFanCard * scale + fanHeadroom + 4
        }
        return bottom + 12
    }

    /// The largest a card of the viewer's own can stand where the stack's and the hand's are equally large.
    static func largestOwnCard(fitting available: CGFloat, isSeated: Bool, labelHeight: CGFloat) -> CGFloat {
        let fixed = isSeated ? 6 + handHeadroom + 12 : 4 + 6 + labelHeight + 2 + 6 + fanHeadroom + 4 + 12 // as `ownHeight` adds them up
        return (available - 8 - fixed) / (stackHeightPerCardHeight + (isSeated ? 1 : watchedFanCard / handCard))
    }

    /// The largest scale, up to 1, at which the page is no taller than `available` less a little air (text
    /// metrics are estimates to a point or two); `minimumScale` if none is.
    static func scale(fitting available: CGFloat, width: CGFloat, opponents: Int, isSeated: Bool, labelHeight: CGFloat, utilityRowHeight: CGFloat) -> CGFloat {
        scale(fitting: available) {
            height(scale: $0, width: width, opponents: opponents, isSeated: isSeated, labelHeight: labelHeight, utilityRowHeight: utilityRowHeight)
        }
    }

    /// The same for some of the page's parts: `needed` is their height at a scale.
    static func scale(fitting available: CGFloat, _ needed: (CGFloat) -> CGFloat) -> CGFloat {
        let room = available - 8
        var low = minimumScale
        var high: CGFloat = 1
        if needed(high) <= room { return high }
        if needed(low) >= room { return low }
        // The height only grows with the scale (in a straight line, bent where the plates' stacks stop growing),
        // so halving the range closes in on the scale that just fits.
        for _ in 0..<16 {
            let middle = (low + high) / 2
            if needed(middle) <= room { low = middle } else { high = middle }
        }
        return low
    }
}
