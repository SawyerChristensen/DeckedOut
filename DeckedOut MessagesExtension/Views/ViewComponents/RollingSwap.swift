//
//  RollingSwap.swift
//  DeckedOut MessagesExtension
//
//  One of two views on a line, the other rolling up into its place as it rolls up and out: what
//  `RollingCaption` does for a line of text, for two views that aren't text alone (a button, a price
//  with a lock beside it). Each stays centred on the line's middle the whole way, however much wider
//  one is than the other.
//

import SwiftUI

struct RollingSwap<First: View, Second: View>: View {
    /// Which of the two has the line.
    let showsFirst: Bool
    @ViewBuilder var first: First
    @ViewBuilder var second: Second
    @Environment(\.showsOnlyCurrentSwap) private var showsOnlyCurrent

    var body: some View {
        if showsOnlyCurrent {
            if showsFirst { first } else { second }
        } else {
            row
        }
    }

    private var row: some View {
        // Both are in the row the whole time, the one off the line only undrawn, rather than one leaving
        // as the other arrives with a transition: a view on its way in or out is drawn where it stands in
        // whatever layer holds it, and the menu holds this line in layers that start at its left end —
        // which moves as the line changes width and centres itself again, and brought a wider line in
        // from the right and took the one before it off to the left.
        RollingSwapRow(showsFirst: showsFirst) {
            // Each is `fixedSize`: once placed, a ZStack offers what's in it the stack's width rounded to the
            // pixel, which can be a third of a point short of a line of text and cut it off ("Card Ba…").
            ZStack { first.fixedSize() } //one view to the row, whatever is built inside
                .modifier(RollingSwapTurn(isShown: showsFirst))
            ZStack { second.fixedSize() }
                .modifier(RollingSwapTurn(isShown: !showsFirst))
        }
    }
}

extension EnvironmentValues {
    /// Only the view that has the line, with nothing waiting off it: for an `accessibilityRepresentation`.
    /// `accessibilityHidden` isn't enough there: a swap inside another's shown side is brought back whole
    /// (see `accessibilityHidden(while:)`), and VoiceOver read what was off the line too.
    @Entry var showsOnlyCurrentSwap = false
}

/// A view's turn on the line, or off it. One coming on rises from below and one going off carries on up,
/// so where it's drawn goes by which way it's headed as well as how far along it is.
private struct RollingSwapTurn: ViewModifier, Animatable {
    /// Where it's headed: onto the line, or off it.
    var isShown: Bool
    /// How much of it is on the line: 1 on it, 0 off it, and everything between as it rolls.
    var onLine: CGFloat

    init(isShown: Bool) {
        self.isShown = isShown
        onLine = isShown ? 1 : 0
    }

    var animatableData: CGFloat {
        get { onLine }
        set { onLine = newValue }
    }

    func body(content: Content) -> some View {
        let distance: CGFloat = 10
        content
            .modifier(RollingSwapLift(y: (isShown ? distance : -distance) * (1 - onLine)))
            .opacity(min(max(onLine, 0), 1))
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}

/// A shift up or down that's where it's told to be at once. The view off the line rests above it, where
/// it went, and has to be below it the moment it's wanted back: `offset(y:)` animates that jump for itself
/// when the roll starts in an animation, and brought the view down from above instead of up from below.
private struct RollingSwapLift: GeometryEffect {
    var y: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 0, y: y))
    }
}

/// The two views on one middle, in a row as wide as the one that has the line. The row changes width as
/// the line changes hands, and the pair stay where they are.
private struct RollingSwapRow: Layout {
    var showsFirst: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(proposal) }
        let shown = showsFirst ? sizes.first : sizes.last
        return CGSize(width: shown?.width ?? 0, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let size = subview.sizeThatFits(proposal)
            subview.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(size))
        }
    }
}
