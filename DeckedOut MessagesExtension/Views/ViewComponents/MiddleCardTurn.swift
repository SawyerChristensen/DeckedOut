//
//  MiddleCardTurn.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/24/26.
//

import SwiftUI

/// Turns the menu's title, or the line under it, over with the middle card of the hand.
///
/// The hand goes over a card at a time. Between the games and the themes it goes from one side to the other,
/// so the middle card starts part way through; into a deck's preview and back it goes from the middle out, so
/// the middle card starts at once. Either way this runs on that card's own animation
/// (`MenuCardWheel.middleTurnAnimation`, `middlePreviewTurnAnimation`), set off by the same change, so the two
/// go over together. Reads Reduce Motion itself, as the wheel does, since the menu around it slows down by a
/// different amount.
private struct MiddleCardTurn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let showsThemes: Bool
    let showsPreview: Bool
    /// `showsPreview`, an update later: the wheel deals a preview's cards in one update and turns them in the
    /// next (`MenuCardWheel.showingPreview`), and turned straight from the tap the title could be a frame ahead.
    @State private var isTurnedToPreview = false

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(showsThemes ? -180 : 0), axis: (x: 0, y: 1, z: 0))
            // Over the faces inside as well as the turn: they swap at 90° of the same animation (`FlipOpacity`).
            .animation(MenuCardWheel.middleTurnAnimation(reduceMotion: reduceMotion), value: showsThemes)
            // Over the turn alone: the price line's hint rolls away as a preview opens, on its own animation.
            .animation(MenuCardWheel.middlePreviewTurnAnimation(reduceMotion: reduceMotion)) {
                $0.modifier(TurnOntoSameFace(turn: isTurnedToPreview ? -180 : 0))
            }
            .onChange(of: showsPreview) { isTurnedToPreview = showsPreview }
            .movesInOnePiece() //outside both: the drawer isn't to move the title on them
    }
}

/// A turn onto a side that shows the same as the first: a deck keeps its name while it's previewed. What's on
/// the far side would be drawn mirrored, so past edge-on it's turned a further half turn, which puts it right.
private struct TurnOntoSameFace: GeometryEffect {
    var turn: Double

    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let isFront = abs(turn.remainder(dividingBy: 360)) < 90
        let angle = Angle.degrees(isFront ? turn : turn + 180)
        // `rotation3DEffect`'s own turn and perspective, about the middle.
        var transform = CATransform3DIdentity
        transform.m34 = -1 / max(size.width, size.height, 1)
        transform = CATransform3DRotate(transform, angle.radians, 0, 1, 0)
        transform = CATransform3DTranslate(transform, -size.width / 2, -size.height / 2, 0)
        return ProjectionTransform(transform)
            .concatenating(ProjectionTransform(CGAffineTransform(translationX: size.width / 2, y: size.height / 2)))
    }
}

extension View {
    /// Turned over with the middle card of the menu's hand: onto its themes side while that shows the themes,
    /// and once more, onto the same again, while it shows a deck's preview.
    func turnsWithMiddleCard(showsThemes: Bool, showsPreview: Bool) -> some View {
        modifier(MiddleCardTurn(showsThemes: showsThemes, showsPreview: showsPreview))
    }
}
