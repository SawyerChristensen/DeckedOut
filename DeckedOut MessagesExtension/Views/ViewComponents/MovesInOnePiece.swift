//
//  MovesInOnePiece.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/28/26.
//

import SwiftUI

extension View {
    /// Has the layout around this view move it in one piece, whatever is animating inside it. For the parts of
    /// the menu that turn over between the games and the themes, as Messages' drawer is dragged.
    ///
    /// SwiftUI moves the pictures and the words in a view one by one, each on the animation it finds where it is.
    /// An `.animation(_:value:)` stays the one it finds until something else in the menu changes, and the drawer
    /// growing under a finger isn't a change of the menu's own. So for some seconds after the hand turned over,
    /// each card also followed the drawer on its turn's spring, after its turn's delay, and a new one for every
    /// step of the drag: the hand trailed behind the drawer, or stood still and then jumped. And a picture that
    /// comes in part way, as a card's other side does edge-on, starts out where the layout is going instead of
    /// where the card has got to. Moved in one piece, none of them is moved at all: they stay where they are in it.
    ///
    /// It's held by the middle, which a view that changes width keeps where it is. `height` holds it by its bottom
    /// edge too, for one that changes height, and is the height it's laid out at.
    func movesInOnePiece(fromBottomOf height: CGFloat? = nil) -> some View {
        frame(width: 0, height: height == nil ? nil : 0, alignment: .bottom)
            .geometryGroup()
            .frame(height: height, alignment: .bottom)
            .frame(maxWidth: .infinity)
    }
}
