//
//  GoldTrophy.swift
//  DeckedOut
//
//  The winner's trophy in polished gold, and the glint on it. Mirrored from PocketPoker
//  (`PocketPokerKit/GoldTrophy.swift`): change one and change the other.
//

import SwiftUI
import UIKit

/// The win's trophy in polished gold, on the win screen (`WinScreenView`) and in the finished game's
/// bubble (`GameOverTranscriptView`). Both catch a glint now and then (`GoldTrophyGlint`), where the
/// light strikes the lip.
///
/// Gold turned on a lathe, in a strong light. Across it (`across`), a broad white light a third of
/// the way over, the cup's sides turning away into deeper gold, and a dimmer light caught on the far
/// side. Down it
/// (`down`), the cup's belly going into shade where it narrows to the stem, and the foot a shade
/// deeper. Round it, a thin light along the upper edges and a shade along the lower ones: the rim
/// of a cast shape, lit from above.
///
/// Drawn live, that is several masked layers and a blur, rasterised afresh whenever the trophy moves
/// — so it's drawn once per size and screen, as a picture (`picture`), and kept. A picture moves for
/// nothing.
@MainActor
enum GoldTrophy {
    private static var kept: [Key: UIImage] = [:]
    private static var glints: [Key: CGImage] = [:]

    private struct Key: Hashable {
        let size: CGFloat
        let displayScale: CGFloat
    }

    /// The trophy at `size` — a symbol font's point size — as the kept picture, or drawn live if the
    /// picture couldn't be drawn. Takes the frame `Image(systemName: "trophy.fill")` would at that
    /// size.
    @ViewBuilder
    static func image(size: CGFloat, displayScale: CGFloat) -> some View {
        if let picture = picture(size: size, displayScale: displayScale) {
            Image(uiImage: picture)
        } else {
            glyph(size: size)
        }
    }

    /// The trophy at `size`, drawn once per size and screen and kept.
    static func picture(size: CGFloat, displayScale: CGFloat) -> UIImage? {
        let key = Key(size: size, displayScale: displayScale)
        if let picture = kept[key] { return picture }
        let renderer = ImageRenderer(content: glyph(size: size))
        renderer.scale = displayScale
        guard let picture = renderer.uiImage else { return nil }
        kept[key] = picture
        return picture
    }

    // MARK: The glint

    /// Where the light strikes hardest, as a fraction of the picture's frame: on the lip, over the
    /// cup's white (`across`, a third of the way over). Where a glint belongs.
    static let glintSpot = UnitPoint(x: 0.33, y: 0.07)
    /// One glint every `glintPeriod` seconds: growing for `glintGrow` while it turns, then shrinking
    /// away for `glintFade`, a quarter turn (`glintTurn`) over the two.
    static let glintPeriod: TimeInterval = 4.5
    static let glintGrow: TimeInterval = 0.45
    static let glintFade: TimeInterval = 0.6
    static let glintTurn: CGFloat = .pi / 2

    /// How far a glint's long rays reach from its centre, for the trophy at `size`.
    static func glintReach(size: CGFloat) -> CGFloat { 0.28 * size }

    /// A glint for the trophy at `size`, centred in its picture: long thin rays up, down and
    /// across, short ones on the diagonals, a white core and a faint warm halo. Drawn once per size
    /// and screen and kept.
    static func glint(size: CGFloat, displayScale: CGFloat) -> CGImage? {
        let key = Key(size: size, displayScale: displayScale)
        if let glint = glints[key] { return glint }
        let reach = glintReach(size: size)
        let side = Int((2 * reach * displayScale).rounded(.up))
        guard side > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: displayScale, y: displayScale)
        let centre = CGPoint(x: reach, y: reach)

        func light(_ stops: [(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat, at: CGFloat)],
                   out to: CGFloat) {
            let colors = stops.map { CGColor(srgbRed: $0.red, green: $0.green, blue: $0.blue, alpha: $0.alpha) }
            guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray,
                                            locations: stops.map(\.at)) else { return }
            context.drawRadialGradient(gradient, startCenter: centre, startRadius: 0,
                                       endCenter: centre, endRadius: to, options: [])
        }
        /// A ray through the centre at `angle`: tips `length` out each way, `width` across the
        /// middle, its sides drawn in towards the tips.
        func ray(length: CGFloat, width: CGFloat, angle: CGFloat) -> CGPath {
            func at(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
                CGPoint(x: centre.x + along * cos(angle) - across * sin(angle),
                        y: centre.y + along * sin(angle) + across * cos(angle))
            }
            let path = CGMutablePath()
            path.move(to: at(length, 0))
            path.addQuadCurve(to: at(0, width / 2), control: at(length * 0.12, width * 0.18))
            path.addQuadCurve(to: at(-length, 0), control: at(-length * 0.12, width * 0.18))
            path.addQuadCurve(to: at(0, -width / 2), control: at(-length * 0.12, -width * 0.18))
            path.addQuadCurve(to: at(length, 0), control: at(length * 0.12, -width * 0.18))
            path.closeSubpath()
            return path
        }

        // The halo, falling away smoothly so it has no edge.
        light([(1, 0.95, 0.75, 0.40, 0), (1, 0.95, 0.75, 0.20, 0.25), (1, 0.95, 0.75, 0.07, 0.55),
               (1, 0.95, 0.75, 0, 1)], out: 0.45 * reach)
        // The short rays, on the diagonals.
        for angle in [CGFloat.pi / 4, 3 * .pi / 4] {
            context.saveGState()
            context.addPath(ray(length: 0.42 * reach, width: 0.12 * reach, angle: angle))
            context.clip()
            light([(1, 1, 1, 0.8, 0), (1, 0.96, 0.82, 0.4, 0.45), (1, 0.96, 0.82, 0, 1)], out: 0.42 * reach)
            context.restoreGState()
        }
        // The long rays, up and down and across.
        for angle in [CGFloat(0), .pi / 2] {
            context.saveGState()
            context.addPath(ray(length: reach, width: 0.16 * reach, angle: angle))
            context.clip()
            light([(1, 1, 1, 1, 0), (1, 0.98, 0.88, 0.85, 0.3), (1, 0.96, 0.82, 0.35, 0.7),
                   (1, 0.96, 0.82, 0, 1)], out: reach)
            context.restoreGState()
        }
        // The core.
        light([(1, 1, 1, 1, 0), (1, 1, 1, 0.85, 0.4), (1, 1, 1, 0, 1)], out: 0.17 * reach)

        guard let glint = context.makeImage() else { return nil }
        glints[key] = glint
        return glint
    }

    /// The trophy drawn live: the symbol, its gold, and its rim.
    private static func glyph(size: CGFloat) -> some View {
        let trophy = Image(systemName: "trophy.fill").font(.system(size: size))
        let rim = size * 0.026
        let soften = size * 0.004
        return trophy
            .foregroundStyle(.clear)
            .overlay {
                ZStack {
                    LinearGradient(stops: across, startPoint: .leading, endPoint: .trailing)
                    LinearGradient(stops: down, startPoint: .top, endPoint: .bottom)
                        .blendMode(.multiply)
                }
                .mask { trophy }
            }
            .overlay {
                Color.white.opacity(0.85)
                    .mask { edge(of: trophy, dy: rim) }
                    .blur(radius: soften)
                    .mask { trophy }
                Color(red: 0.5, green: 0.27, blue: 0.02).opacity(0.45)
                    .mask { edge(of: trophy, dy: -rim) }
                    .blur(radius: soften)
                    .mask { trophy }
            }
    }

    /// The band of `glyph` that `glyph` moved down by `dy` leaves uncovered: its upper edges for a
    /// positive `dy`, its lower ones for a negative one.
    private static func edge(of glyph: some View, dy: CGFloat) -> some View {
        ZStack {
            glyph
            glyph.offset(y: dy).blendMode(.destinationOut)
        }
        .compositingGroup()
    }

    /// The gold from side to side, as the light falls across a turned cup: white where it strikes,
    /// a third of the way over, and broad enough to read as a strong light.
    private static let across: [Gradient.Stop] = [
        .init(color: Color(red: 0.78, green: 0.55, blue: 0.15), location: 0.00),
        .init(color: Color(red: 1.00, green: 0.80, blue: 0.33), location: 0.12),
        .init(color: Color(red: 1.00, green: 0.92, blue: 0.52), location: 0.21),
        .init(color: Color(red: 1.00, green: 1.00, blue: 0.96), location: 0.30),
        .init(color: Color(red: 1.00, green: 1.00, blue: 0.90), location: 0.36),
        .init(color: Color(red: 1.00, green: 0.92, blue: 0.55), location: 0.45),
        .init(color: Color(red: 0.96, green: 0.75, blue: 0.29), location: 0.64),
        .init(color: Color(red: 0.88, green: 0.62, blue: 0.18), location: 0.76),
        .init(color: Color(red: 1.00, green: 0.90, blue: 0.56), location: 0.89),
        .init(color: Color(red: 0.80, green: 0.56, blue: 0.16), location: 1.00),
    ]

    /// Light and shade from top to bottom, multiplied over `across`: the lip in full light, the
    /// belly of the cup going into shade where it narrows (about halfway down the symbol), the
    /// stem lit again, and the foot a shade deeper.
    private static let down: [Gradient.Stop] = [
        .init(color: .white, location: 0.00),
        .init(color: .white, location: 0.32),
        .init(color: Color(red: 0.98, green: 0.93, blue: 0.85), location: 0.44),
        .init(color: Color(red: 0.87, green: 0.68, blue: 0.45), location: 0.54),
        .init(color: .white, location: 0.64),
        .init(color: Color(red: 0.97, green: 0.93, blue: 0.85), location: 0.78),
        .init(color: Color(red: 0.89, green: 0.76, blue: 0.57), location: 1.00),
    ]
}

/// A glint on the gold trophy, laid over its picture (`GoldTrophy.image`) at the same `size`: a star
/// that comes up on the lip where the light strikes, turning as it grows, and shrinks away — the
/// first at `start` (on `Date.timeIntervalSinceReferenceDate`'s clock), then one every few seconds.
///
/// Carried by Core Animation, in the render server, so nothing in the app runs as it plays; held
/// out of sight while `isRunning` is off or it isn't on a screen. Not there at all with Reduce
/// Motion on: it's decoration. Nor in a picture of the screen (`ImageRenderer`), which can't draw it.
struct GoldTrophyGlint: View {
    let size: CGFloat
    let start: TimeInterval
    let isRunning: Bool

    init(size: CGFloat, start: TimeInterval, isRunning: Bool = true) {
        self.size = size
        self.start = start
        self.isRunning = isRunning
    }

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion, let glint = GoldTrophy.glint(size: size, displayScale: displayScale) {
            GeometryReader { frame in
                GlintPlayer(picture: glint, scale: displayScale, start: start, isRunning: isRunning)
                    .frame(width: CGFloat(glint.width) / displayScale, height: CGFloat(glint.height) / displayScale)
                    .position(x: frame.size.width * GoldTrophy.glintSpot.x,
                              y: frame.size.height * GoldTrophy.glintSpot.y)
            }
            .environment(\.layoutDirection, .leftToRight) // the trophy's picture isn't mirrored for a language that reads right to left, so nor is this
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// The glint playing: grown and shrunk by one layer, turned by another inside it — two animations on
/// the one layer's transform would have the second undo the first.
private struct GlintPlayer: UIViewRepresentable {
    let picture: CGImage
    let scale: CGFloat
    let start: TimeInterval
    let isRunning: Bool

    func makeUIView(context: Context) -> GlintView {
        GlintView()
    }

    func updateUIView(_ view: GlintView, context: Context) {
        view.show(picture, scale: scale, start: start, isRunning: isRunning)
    }

    final class GlintView: UIView {
        /// Grows and shrinks.
        private let size = CALayer()
        /// Turns, and holds the picture.
        private let star = CALayer()
        private var start: TimeInterval?
        private var isRunning = false
        private static let key = "glint"

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            star.contentsGravity = .resize
            size.addSublayer(star)
            // Out of sight but while a glint plays: only the animation brings it up.
            size.opacity = 0
            layer.addSublayer(size)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func show(_ picture: CGImage, scale: CGFloat, start: TimeInterval, isRunning: Bool) {
            if start != self.start {
                stop()
            }
            self.start = start
            self.isRunning = isRunning
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            star.contents = picture
            star.contentsScale = scale
            CATransaction.commit()
            keepGoing()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for layer in [size, star] {
                layer.bounds = CGRect(origin: .zero, size: bounds.size)
            }
            size.position = CGPoint(x: bounds.midX, y: bounds.midY)
            star.position = CGPoint(x: bounds.midX, y: bounds.midY)
            CATransaction.commit()
            keepGoing()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            keepGoing()
        }

        private func stop() {
            size.removeAnimation(forKey: Self.key)
            star.removeAnimation(forKey: Self.key)
        }

        /// Sets it going, in step with its clock, or stops it.
        private func keepGoing() {
            guard isRunning, let start, window != nil, !bounds.isEmpty else {
                stop()
                return
            }
            guard size.animation(forKey: Self.key) == nil else { return }
            let period = GoldTrophy.glintPeriod
            let life = GoldTrophy.glintGrow + GoldTrophy.glintFade
            func at(_ time: TimeInterval) -> NSNumber { NSNumber(value: time / period) }
            // On the layers' clock, when the first glint comes: earlier, for one already under way.
            let begins = layer.convertTime(CACurrentMediaTime(), from: nil)
                + (start - Date.timeIntervalSinceReferenceDate)

            let grows = CAKeyframeAnimation(keyPath: "transform.scale")
            grows.values = [0, 1, 0, 0]
            grows.keyTimes = [0, at(GoldTrophy.glintGrow), at(life), 1]
            grows.timingFunctions = [
                // Out fast and settling, then going quicker as it goes.
                CAMediaTimingFunction(controlPoints: 0.33, 1, 0.68, 1),
                CAMediaTimingFunction(controlPoints: 0.55, 0.085, 0.68, 0.53),
                CAMediaTimingFunction(name: .linear),
            ]
            let shows = CABasicAnimation(keyPath: "opacity")
            shows.fromValue = 1
            shows.toValue = 1
            let sizing = CAAnimationGroup()
            sizing.animations = [grows, shows]

            let turns = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            turns.values = [0, GoldTrophy.glintTurn, GoldTrophy.glintTurn]
            turns.keyTimes = [0, at(life), 1]
            turns.calculationMode = .linear

            for (target, animation) in [(size, sizing as CAAnimation), (star, turns as CAAnimation)] {
                animation.duration = period
                animation.repeatCount = .infinity
                animation.beginTime = begins
                // Kept through a trip to the background, which would otherwise take it off.
                animation.isRemovedOnCompletion = false
                target.add(animation, forKey: Self.key)
            }
        }
    }
}
