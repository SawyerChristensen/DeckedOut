//
//  CardFoil.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 10/13/26.
//

import SwiftUI
import UIKit
import CoreMotion
import simd
#if canImport(PocketPokerKit)
import PocketPokerKit
#endif

/// Holographic foil on a card back: a picture that isn't there while the card faces you square and
/// comes up in a hologram's colours as the phone is turned — the spider on the Spiderweb, the seal
/// on the Koi, the foxes on the Enchanted.
///
/// A back's foil is the asset named after it with "Foil" on the end (`cardBackWebFoil`): white where
/// the foil is and see-through everywhere else, on the same 700×1000 canvas as the back, so laid over
/// the back edge to edge it lands exactly where it was drawn. Only its shape counts; the colours are
/// the hologram's. A back without one draws as it always has.
enum CardFoil {
    /// The foil asset for `back`, or nil for a back without foil.
    static func name(for back: String) -> String? {
        if let known = names[back] { return known }
        let name = back + "Foil"
        let found = UIImage(named: name, in: .kit, with: nil) == nil ? nil : name
        names[back] = .some(found)
        return found
    }

    /// Looked up once a back: the theme fan asks on every frame of a turn.
    private static var names: [String: String?] = [:]

    /// The backs whose foil has a hairline of shade along its lower edges, as if it were pressed into
    /// the card. It's left off the others, where it would land on pale art of the back's own, as grey
    /// streaks on the Swiss cross.
    static let pressed: Set<String> = [
        "cardBackKoi", "cardBackWeb", "cardBackAustria", "cardBackGermany",
        "cardBackKorea", "cardBackNetherlands", "cardBackPoland", "cardBackRussia",
        "cardBackUkraine", "cardBackIndonesia",
    ]
}

extension View {
    /// Lays `back`'s foil over this view, which is that back drawn edge to edge. Nothing for a back
    /// without foil, or for no back.
    ///
    /// The foil answers to the phone being turned (`CardTilt`); `lean` turns it further, for a card
    /// that's tilted on screen as well — under a finger — in the sine of the angle it's turned
    /// through, `x` about its upright axis and `y` about its level one.
    ///
    /// The back and its foil are one layer to whatever is put on the card from outside, so a shadow
    /// falls from the card's outline alone. Left as separate layers, each of the foil's would cast a
    /// shadow of its own, and the foil's lines would throw grey across the back's rim and onto the
    /// cards stacked under it (the Prism's wall, at the edge of a deck).
    func cardFoil(_ back: String?, lean: CGPoint = .zero) -> some View {
        overlay {
            if let back, let foil = CardFoil.name(for: back) {
                TiltedFoil(foil: foil, pressed: CardFoil.pressed.contains(back), lean: lean)
            }
        }
        .compositingGroup()
    }

    /// Hides the foil on every card back inside, while `hidden`: for a card turning over, which is
    /// over too quickly for foil to do anything but flash, or cards out of sight. The foil stays
    /// where it is underneath, so the phone's sensors aren't stopped and started by every turn.
    /// Hidden by anything round it stays hidden: a card that isn't turning, in a fan that's out of
    /// sight, is out of sight too.
    func hidesCardFoil(_ hidden: Bool) -> some View {
        transformEnvironment(\.cardFoilHidden) { $0 = $0 || hidden }
    }
}

extension EnvironmentValues {
    /// Whether a card back's foil is held hidden, by `hidesCardFoil`.
    @Entry var cardFoilHidden = false
}

/// A foil, leaning with the phone and with whatever else `lean` says.
private struct TiltedFoil: View {
    let foil: String
    let pressed: Bool
    let lean: CGPoint

    /// Who this foil is to `CardTilt`, which listens to the phone while any foil is on screen.
    @State private var watcher = UUID()

    @Environment(\.cardFoilHidden) private var foilHidden
    @Environment(\.isBubblePicture) private var isBubblePicture
    private var hidden: Bool { foilHidden || isBubblePicture }

    var body: some View {
        // Hidden, it doesn't follow the phone: read here, every reading would draw it again, eased
        // over every frame of the screen's in between, for nobody — and a fan has dozens of cards
        // out of sight for each one showing. Shown again, it takes up the lean as it stands, at once
        // rather than swept there from square.
        let phone = hidden ? .zero : CardTilt.shared.lean
        CardFoilSheen(foil: Image(foil, bundle: .kit), pressed: pressed,
                      lean: CGPoint(x: phone.x + lean.x, y: phone.y + lean.y))
            .opacity(hidden ? 0 : 1)
            .transaction(value: hidden) { $0.animation = nil }
            .onAppear { if !isBubblePicture { CardTilt.shared.watch(watcher) } }
            .onDisappear { CardTilt.shared.unwatch(watcher) }
    }
}

/// The foil's look at one lean, with nothing else in it, so it can be drawn and judged off the phone.
///
/// Square to the viewer there's nothing: the foil comes up from 10° of turn and is all there by
/// 20°, whether it's the phone that's turned (`CardTilt`) or a card tilted on screen under a
/// finger. Its colours are a hologram's, in bands across the card that keep rolling round as it
/// turns further, and a band of light runs across it on the way. The foil itself stays exactly
/// where it was drawn: only its colours and the light move. On some backs (`CardFoil.pressed`) a
/// hairline of shade along its lower edges, as if it were pressed into the card, lifts it off the
/// art.
///
/// The lean is what animates, so everything is worked out afresh on every frame in between: the
/// phone's readings come 30 a second and are eased from one to the next at the screen's own rate,
/// and the colours come round again without a jump.
struct CardFoilSheen: View, Animatable {
    /// White where there's foil, see-through where there isn't.
    let foil: Image
    /// Whether it has the pressed edge.
    let pressed: Bool
    /// How far the card is turned from square, in the sine of the angle.
    var lean: CGPoint

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(lean.x, lean.y) }
        set { lean = CGPoint(x: newValue.first, y: newValue.second) }
    }

    var body: some View {
        let turn = hypot(lean.x, lean.y)
        let reveal = Self.smoothstep(Self.hidden, Self.shown, turn)
        // The way it's turned; down the card's diagonal when it isn't, where nothing shows anyway.
        let way = turn > 0.0001 ? CGPoint(x: lean.x / turn, y: lean.y / turn) : CGPoint(x: 0.7071, y: 0.7071)
        // The colours come round again every `spectrumRound`, so sliding them on by whole rounds
        // changes nothing: they keep rolling for as far as the card is turned, where a run that
        // simply slid would run out at one end and leave the foil in its last colour.
        let phase = (turn * Self.colourTravel).truncatingRemainder(dividingBy: Self.spectrumRound)
        // The light is over the middle of the card halfway through the foil coming up.
        let glint = 0.5 + (turn - (Self.hidden + Self.shown) / 2) * Self.glintTravel

        // No compositing group: each layer fades with `reveal` on its own and blends straight onto
        // the back, which spares every foil card an offscreen pass on every turn of the phone.
        ZStack {
            if pressed {
                foil
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(.black.opacity(Self.pressedShade))
                    .visualEffect { content, proxy in
                        content.offset(x: proxy.size.width * Self.pressedDepth,
                                       y: proxy.size.width * Self.pressedDepth * 1.4)
                    }
            }
            foil
                .resizable()
                .renderingMode(.template)
                .foregroundStyle(LinearGradient(stops: Self.spectrum,
                                                startPoint: Self.point(0.5 - Self.spectrumLength / 2 - phase, along: way),
                                                endPoint: Self.point(0.5 + Self.spectrumLength / 2 - phase, along: way)))
            foil
                .resizable()
                .renderingMode(.template)
                .foregroundStyle(LinearGradient(colors: [.white.opacity(0), .white.opacity(Self.glintStrength), .white.opacity(0)],
                                                startPoint: Self.point(glint - Self.glintWidth, along: way),
                                                endPoint: Self.point(glint + Self.glintWidth, along: way)))
                .blendMode(.plusLighter)
        }
        .opacity(reveal)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The turn below which there's no foil to see, and past which it's all there, in the sine of the
    /// angle: 10° and 20°.
    static let hidden = 0.174
    static let shown = 0.342

    /// How far the colours slide for a turn, in card diagonals per unit of `lean`: once round the
    /// spectrum for every 10° the card turns, so about once as the foil comes up. (In step with
    /// PocketPoker.)
    private static let colourTravel = 2.16
    /// How long the run of colours is, in card diagonals, and how many times round the spectrum it
    /// goes: long enough to cover the card wherever a round's slide leaves it.
    private static let spectrumLength = 3.0
    private static let spectrumRounds = 8
    private static var spectrumRound: Double { spectrumLength / Double(spectrumRounds) }
    /// How far the band of light travels for a turn, how wide it is either side of its middle, and
    /// how bright, all in card diagonals and white.
    private static let glintTravel = 6.0
    private static let glintWidth = 0.16
    private static let glintStrength = 0.9

    /// The pressed edge: how dark, and how far down and to the right of the foil, as a share of the
    /// card's width. The depth is read in `visualEffect`'s closure, off the main actor.
    private static let pressedShade = 0.5
    private nonisolated static let pressedDepth = 0.004

    /// A hologram's colours, deep enough to read on a pale back: rose, amber, green, blue, violet,
    /// `spectrumRounds` times round over `spectrumLength`.
    private static let spectrum: [Gradient.Stop] = {
        let hues = [
            Color(red: 0.98, green: 0.22, blue: 0.66),
            Color(red: 1.00, green: 0.62, blue: 0.12),
            Color(red: 0.30, green: 0.86, blue: 0.36),
            Color(red: 0.12, green: 0.62, blue: 1.00),
            Color(red: 0.56, green: 0.30, blue: 1.00),
        ]
        let count = hues.count * spectrumRounds
        return (0...count).map { Gradient.Stop(color: hues[$0 % hues.count], location: Double($0) / Double(count)) }
    }()

    /// The point `distance` along `way` through the card, 0.5 being its middle.
    private static func point(_ distance: Double, along way: CGPoint) -> UnitPoint {
        UnitPoint(x: 0.5 + (distance - 0.5) * way.x, y: 0.5 + (distance - 0.5) * way.y)
    }

    private static func smoothstep(_ low: Double, _ high: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - low) / (high - low)))
        return t * t * (3 - 2 * t)
    }
}

/// How far the phone has been turned, for the foil on card backs, while there's foil on screen.
///
/// Square is whichever way the phone has been held for the last second and a quarter or so, not flat:
/// the foil answers to turning the phone, not to how it happens to be held, and held at an angle it
/// fades away again in about a second.
///
/// Off under Reduce Motion and in Low Power Mode, and wherever there are no sensors (the Simulator,
/// a Mac): the foil stays hidden there, except on a card that's tilted on screen. Readings too small
/// to bring any foil up aren't passed on, so a phone held still in the hand costs nothing; while
/// there is foil to see, every reading is, eased into over the time to the next one.
@Observable
final class CardTilt {
    static let shared = CardTilt()

    /// How far the phone is turned from square, in the sine of the angle, pointing the way it turned
    /// on the screen: `x` across, `y` up.
    ///
    /// The turn is the whole angle the phone has turned through since square, tipped, rocked or
    /// spun, so it counts the same however upright the phone is held. Gravity alone can't tell that:
    /// a phone held near upright and rocked side to side turns about a line that's nearly plumb, so
    /// down hardly moves, and a 25° rock that way showed no foil at all.
    private(set) var lean = CGPoint.zero

    @ObservationIgnored private var watchers = Set<UUID>()
    /// The phone's attitude, averaged over the last second and a quarter: which way is square for the
    /// way the phone is held.
    @ObservationIgnored private var rest: simd_quatd?
    /// Where the readings have got to, passed on to `lean` only when they make a difference to it.
    @ObservationIgnored private var heard = CGPoint.zero

    /// How much of the way to each reading square moves: about a second and a quarter to catch up, at
    /// 30 a second.
    private static let settle = 0.026
    /// How much of the way to each reading the lean moves, which smooths out a hand's tremor.
    private static let follow = 0.35
    /// Smaller changes than this don't show. It's kept far below what does: a coarser one held the
    /// foil back while it faded, a few readings at a time, and the fade went in steps.
    private static let threshold = 0.0005
    /// The time between readings, which is how long each is eased into.
    private static let interval = 1.0 / 30

    private init() {
        let center = NotificationCenter.default
        for name in [UIAccessibility.reduceMotionStatusDidChangeNotification,
                     Notification.Name.NSProcessInfoPowerStateDidChange] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                CardTilt.shared.refresh()
            }
        }
    }

    func watch(_ watcher: UUID) {
        watchers.insert(watcher)
        refresh()
    }

    func unwatch(_ watcher: UUID) {
        watchers.remove(watcher)
        refresh()
    }

    /// Listens to the phone while there's foil on screen and nothing against it.
    private func refresh() {
        let wanted = !watchers.isEmpty
            && !UIAccessibility.isReduceMotionEnabled
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
        let sensor = GravitySensor.shared
        if wanted, !sensor.isListening(self), sensor.isAvailable {
            sensor.listen(self) { CardTilt.shared.read($0) }
        } else if !wanted, sensor.isListening(self) {
            sensor.stopListening(self)
            rest = nil
            heard = .zero
            if lean != .zero { lean = .zero }
        }
    }

    private func read(_ motion: CMDeviceMotion) {
        let q = motion.attitude.quaternion
        let now = simd_quatd(ix: q.x, iy: q.y, iz: q.z, r: q.w)
        let square = rest.map { simd_slerp($0, now, Self.settle) } ?? now
        rest = square
        // The turn from square, as an axis in the phone's own frame (x across the screen, y up it, z
        // out of it) as long as the angle. The attitude takes the phone's frame to the world's.
        var change = square.inverse * now
        if change.real < 0 { change = -change }
        let half = simd_length(change.imag)
        let angle = 2 * atan2(half, change.real)
        let rotation = half > 1e-9 ? change.imag / half * angle : SIMD3<Double>()
        let turned = sin(min(angle, .pi / 2))
        // Tipped (about x), the foil's colours run up the card; rocked (about y) or spun (about z),
        // across it.
        let way = CGPoint(x: rotation.y - rotation.z, y: rotation.x)
        let across = hypot(way.x, way.y)
        let target = across > 0.000_001 ? CGPoint(x: way.x / across * turned, y: way.y / across * turned) : .zero
        heard = CGPoint(x: heard.x + (target.x - heard.x) * Self.follow,
                        y: heard.y + (target.y - heard.y) * Self.follow)

        // Below the turn that brings any foil up, the foil looks the same whatever the lean is.
        let next = hypot(heard.x, heard.y) < CardFoilSheen.hidden ? .zero : heard
        guard abs(next.x - lean.x) + abs(next.y - lean.y) > Self.threshold || (next == .zero && lean != .zero) else { return }
        withAnimation(.linear(duration: Self.interval)) { lean = next }
    }
}
