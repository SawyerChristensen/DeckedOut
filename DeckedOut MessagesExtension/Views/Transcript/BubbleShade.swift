//
//  BubbleShade.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/29/26.
//

import SwiftUI

extension View {
    /// Lays a transcript bubble's contents over the shade round the edges of its felt (`BubbleShade`), and leaves
    /// them where the page would have put them. On the bubble's root.
    func bubbleShade() -> some View {
        // The page is a few points shorter than its contents (Messages keeps room for the tail), which hang over it by
        // as much above as below. The shade goes by the page, which is what Messages cuts the bubble out of.
        Color.clear
            .overlay { self }
            .background { BubbleShade().ignoresSafeArea() }
    }
}

/// The shade across the top of a transcript bubble's felt and down both sides, over the cloth and under everything
/// lying on it, so that the bubble doesn't look flat: the same as PocketPoker's bubbles have, which is the shadow of its
/// table's rail. None along the foot, where the felt meets the caption: the sides run on down behind it. Only in Dark
/// Mode.
///
/// Drawn once, into a picture of the top corners with a point between them and one under them to stretch, which every
/// bubble shares. Live, it would be a blur for each bubble in the chat, made again on every frame of a scroll.
private struct BubbleShade: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        if colorScheme == .dark, let picture = Self.picture(scale: displayScale) {
            Image(uiImage: picture)
                .resizable(capInsets: EdgeInsets(top: Self.corner, leading: Self.corner, bottom: 0, trailing: Self.corner),
                           resizingMode: .stretch)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // PocketPoker's own.
    private static let strength: Double = 0.35
    private static let width: CGFloat = 16
    private static let blur: CGFloat = 8

    /// The bubble's corners, as Messages cuts them.
    private static let cornerRadius: CGFloat = 20
    /// How far in from an edge the shade reaches.
    private static let reach = width / 2 + 3 * blur
    /// How much of the picture a corner takes: past it, the edge is the same all along.
    private static let corner = cornerRadius + reach

    @MainActor private static var kept: (scale: CGFloat, picture: UIImage)?

    @MainActor private static func picture(scale: CGFloat) -> UIImage? {
        if let kept, kept.scale == scale { return kept.picture }
        // Not clipped to the corners: Messages does that, and the shade runs on under its cut.
        let renderer = ImageRenderer(content: RoundedRectangle(cornerRadius: cornerRadius, style: .circular)
            .stroke(.black.opacity(strength), lineWidth: width)
            .blur(radius: blur)
            .frame(width: 2 * corner + 1, height: 2 * corner + 1) //its foot is cut off, below the row that's stretched
            .frame(height: corner + 1, alignment: .top)
            .clipped())
        renderer.scale = scale
        guard let picture = renderer.uiImage else { return nil }
        kept = (scale, picture)
        return picture
    }
}
