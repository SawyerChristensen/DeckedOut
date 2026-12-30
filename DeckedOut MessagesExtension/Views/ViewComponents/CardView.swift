//
//  CardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 1/2/26.
//

import SwiftUI

struct CardView: View { //where only one side is a (letter?)
    var frontImage: String = ""
    /// A pre-baked front bitmap (e.g. the main menu's composited game-logo cards). When set, it's
    /// drawn directly and the string-based theming/validation of `frontImage` is skipped — the card
    /// is already a flattened image, so there's no themed variant or asset name to resolve.
    var frontUIImage: UIImage? = nil
    var backLetter: String?
    var backImageName: String? = nil //custom card-back image; overrides the user's selected card back
    var cardHeight : CGFloat = 150
    var rotation: Double = 0 //default to face up
    /// When true (default), the front/back asset names are validated to exist in this build,
    /// falling back to defaults. This guards transcript/game views where a peer may send a name
    /// from a newer version. Set to `false` in trusted local contexts (the menu) where the assets
    /// are guaranteed present, to skip the main-thread `UIImage(named:)` existence check.
    var validatesAssetNames: Bool = true
    /// When true (default), `frontImage` is treated as an actual playing card (e.g. `aceClubs`)
    /// and the equipped theme's `fronts` suffix is applied to swap in its custom artwork.
    /// Set to `false` when `frontImage` is *not* a playing card — e.g. the menu's game-logo
    /// cards or a theme's card-back shown as a front — since those have no themed variant and
    /// would resolve to a missing asset (blank card) under a theme that defines `fronts`.
    var themesFront: Bool = true
    /// When true, a playing card has its large letters whatever the player's pick: for cards a game shows too
    /// small for the painted corner to be read (the hands across a Cribbage table of three or four).
    var alwaysEnlarged: Bool = false
    /// Draws a playing card's face turned away from the viewer, for another seat's hand: see `CardFace.upsideDown`.
    /// A painted front looks the same either way up, so it doesn't turn.
    var upsideDown: Bool = false

    @ObservedObject private var cardBackSelection = CurrentTheme.shared
    @Environment(\.pictureDeck) private var pictureDeck
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }

    /// Someone else's deck, by its back, if the card is of one.
    private var othersBack: String? { backImageName ?? pictureDeck }

    /// The playing card `frontImage` names (`aceClubs`), drawn as a table face (`CardFace`) while the
    /// cards are enlarged (`CurrentTheme.drawsFronts`). Nil for anything else — a joker, a game's
    /// logo card, or any card while they're shrunk — which is shown as the painted asset
    /// `resolvedFrontName` names.
    private var playingCard: Card? {
        alwaysEnlarged || cardBackSelection.drawsFronts(of: pictureDeck ?? cardBackSelection.selectedName) ? Card(imageName: frontImage) : nil
    }

    /// The deck a playing card's face is drawn in: when `backImageName` is set, the card belongs to
    /// someone else (an opponent), so it's *that* back's deck — never the local user's equipped
    /// one. A back this build doesn't know deals classic faces.
    private var faceStyle: CardFace.Style {
        .of(back: othersBack ?? cardBackSelection.selectedName)
    }

    /// The resolved painted front asset name. Themed only for actual playing cards (`themesFront`);
    /// validated with fallback only when `validatesAssetNames`.
    ///
    /// When `backImageName` is set, the card belongs to someone else's deck (opponent), so the
    /// front theme is derived from *that* back's theme — never the local user's equipped theme.
    /// If the opponent's back doesn't match a known local theme, the front falls back to the
    /// default (un-themed) artwork.
    private var resolvedFrontName: String {
        guard themesFront else { return frontImage }
        if let othersBack {
            guard let suffix = DeckTheme.theme(forLogoCard: othersBack)?.fronts else { return frontImage }
            let themed = frontImage + suffix
            if !validatesAssetNames { return themed }
            return CurrentTheme.imageExists(themed) ? themed : frontImage
        }
        return validatesAssetNames ? cardBackSelection.frontName(for: frontImage)
                                   : cardBackSelection.themedFrontName(for: frontImage)
    }

    /// The resolved back asset name, validated with fallback only when `validatesAssetNames`.
    private var resolvedBackName: String {
        let rawBack = othersBack ?? cardBackSelection.selectedName
        return validatesAssetNames ? CurrentTheme.existingBackName(rawBack) : rawBack
    }

    @ViewBuilder
    private var backImage: some View {
        if let letter = backLetter {
            LetterCardImage(character: letter, overrideCardBackName: othersBack)
        } else {
            CrossfadingBackImage(name: resolvedBackName)
        }
    }

    var body: some View {
        ZStack {
            // BACK VIEW
            backImage
                .frame(height: cardHeight)
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .modifier(FlipOpacity(rotation: rotation + 180))
            
            
            // FRONT VIEW — the front swaps instantly when the card or its deck changes (cross-fade
            // disabled for now).
            ZStack {
                if let frontUIImage {
                    Image(uiImage: frontUIImage)
                        .resizable()
                        .aspectRatio(0.7, contentMode: .fit)
                } else if let playingCard {
                    FittedCardFace(card: playingCard, style: faceStyle, upsideDown: upsideDown)
                        .compositingGroup() // fades as one picture, as a painted front does: piece by piece, its white shows through its suits
                } else {
                    Image(resolvedFrontName)
                        .resizable()
                        .aspectRatio(0.7, contentMode: .fit)
                }
            }
            .frame(height: cardHeight)
            .modifier(FlipOpacity(rotation: rotation))
        }
        .rotation3DEffect(
            .degrees(rotation),
            axis: (x: 0.0, y: 1.0, z: 0.0) // Rotate around Y-axis
        )
    }
}

/// A card-back image that cross-fades when `name` changes, instead of popping instantly. Used
/// anywhere a card back is shown standalone — a hand's `CardView`s, and the deck stack (which
/// isn't a `CardView` at all, just stacked back images) — so a theme change (e.g. an opponent's
/// default red back updating to their equipped theme once their invite response arrives) always
/// dissolves rather than snapping.
struct CrossfadingBackImage: View {
    var name: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }

    /// The previously-shown name, laid on top and faded out. `token` guards the deferred cleanup
    /// so a rapid second change doesn't clear a fresh fade.
    @State private var fadingName: String? = nil
    @State private var fadeOpacity: Double = 0
    @State private var token: Int = 0

    var body: some View {
        ZStack {
            Image(name)
                .resizable()
                .aspectRatio(0.7, contentMode: .fit)
                .cardFoil(name)

            if let fadingName {
                Image(fadingName)
                    .resizable()
                    .aspectRatio(0.7, contentMode: .fit)
                    .cardFoil(fadingName)
                    .opacity(fadeOpacity)
            }
        }
        .onChange(of: name) { oldValue, newValue in
            guard oldValue != newValue else { return }
            token += 1
            let current = token
            fadingName = oldValue
            fadeOpacity = 1
            withAnimation(.easeInOut(duration: 0.4).speed(motionSpeed)) {
                fadeOpacity = 0
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(400_000_000.0 / motionSpeed))
                if token == current { fadingName = nil }
            }
        }
    }
}

/// The top card of a discard pile, whose front cross-fades from a discarding opponent's theme into
/// the local player's equipped theme as the opponent's turn ends and the player's begins.
///
/// Game-agnostic: any game's discard pile can drop this in place of a bare `CardView`. The base card
/// always renders `frontImage` under the local player's theme; when `crossfadeFromBack` is set to a
/// discarding opponent's card-back name, the same card is briefly laid on top under *that* back's
/// theme and faded out — so the front dissolves from the opponent's artwork into the player's, and
/// the background never bleeds through mid-transition. The trigger is one-shot: this view consumes
/// (nils out) `crossfadeFromBack` as it begins the fade, so a manager only has to set it.
struct CrossfadingDiscardCard: View {
    var frontImage: String
    /// One-shot trigger, bound to the game manager. Set it to the discarding opponent's card-back
    /// name to start a fade; this view immediately resets it to `nil`.
    @Binding var crossfadeFromBack: String?
    var cardHeight: CGFloat = 150

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }

    /// The opponent back currently laid over the top card, and its fading opacity. `token` guards the
    /// deferred cleanup so a rapid second discard doesn't clear a fresh fade.
    @State private var overlayBack: String? = nil
    @State private var overlayOpacity: Double = 1
    @State private var token: Int = 0

    var body: some View {
        ZStack {
            // Destination: the top card under the local player's equipped theme.
            // It changes at once, even as the pile's glow fades from under a card let go on it: animated, the card
            // that was on top came back for a moment and turned into the new one.
            CardView(frontImage: frontImage, cardHeight: cardHeight)
                .animation(nil, value: frontImage)

            // Source: the same card under the discarding opponent's theme, laid on top and faded out
            // so the front cross-fades into the player's theme. Present only during the brief window
            // after an opponent's card lands.
            if let overlayBack {
                CardView(frontImage: frontImage, backImageName: overlayBack, cardHeight: cardHeight)
                    .opacity(overlayOpacity)
                    .onAppear { // once it's on screen at full strength, so there is something to fade from
                        withAnimation(.easeInOut(duration: 0.4).speed(motionSpeed)) { overlayOpacity = 0 }
                    }
                    .id(token)
            }
        }
        .compositingGroup() // shadowed as one card: the one on top casts none on the one under it
        // `initial`: drawing the pile's only card empties the pile and takes this view with it, so the card discarded next
        // gets a new one, with the trigger already set.
        .onChange(of: crossfadeFromBack, initial: true) { _, newBack in
            guard let newBack else { return }
            crossfadeFromBack = nil // one-shot: consume the trigger

            token += 1
            let current = token
            overlayBack = newBack
            overlayOpacity = 1
            // Remove the overlay once the fade completes (unless a newer fade has since started).
            Task {
                try? await Task.sleep(nanoseconds: UInt64(500_000_000.0 / motionSpeed)) // the fade, and a moment for it to start
                if token == current { overlayBack = nil }
            }
        }
    }
}

/// Another seat's card face up on the table, on its way from that seat's deck into the viewer's own (or, taken back off
/// the table, out of it again), so its suit can be read whatever deck it was played from. Both faces lie here all along:
/// animate `isDown` and one dissolves into the other. The back, and so the card while it is face down, stays the other seat's.
struct ArrivingCardView: View {
    var frontImage: String
    /// The card back of the seat it came from, or nil for a card of the viewer's own, which has nothing to turn into.
    var ownerBack: String?
    var isDown: Bool
    var cardHeight: CGFloat = 150
    var rotation: Double = 0
    var alwaysEnlarged = false
    var upsideDown = false

    static let dissolve = Animation.easeInOut(duration: 0.4)

    /// Whether a card of `ownerBack`'s deck looks any different in the viewer's: whether there is a dissolve to wait for.
    static func turns(from ownerBack: String?) -> Bool {
        guard let ownerBack else { return false }
        return CardFace.Style.of(back: ownerBack) != CardFace.Style.of(back: CurrentTheme.shared.selectedName)
    }

    var body: some View {
        if let ownerBack {
            ZStack {
                CardView(frontImage: frontImage, backImageName: ownerBack, cardHeight: cardHeight, rotation: rotation, alwaysEnlarged: alwaysEnlarged, upsideDown: upsideDown)
                CardView(frontImage: frontImage, cardHeight: cardHeight, rotation: rotation, alwaysEnlarged: alwaysEnlarged, upsideDown: upsideDown)
                    .modifier(FlipOpacity(rotation: rotation)) // its face only
                    .opacity(isDown ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .compositingGroup() // shadowed and faded as one card
        } else {
            CardView(frontImage: frontImage, cardHeight: cardHeight, rotation: rotation, alwaysEnlarged: alwaysEnlarged, upsideDown: upsideDown)
        }
    }
}

/// Which card of an opponent's fan lies over which. Face down, each lies over the one to its left. Face up, each lies
/// under it, so the edge that shows is its right one, where an upside-down face (`CardView.upsideDown`) has its rank.
/// A card changes places while it's edge-on, with nothing of it to see. Painted fronts read from their left edge, so
/// they stay as they lay.
struct OpponentFanOrder: AnimatableModifier {
    let index: Int
    var rotation: Double
    var alwaysEnlarged = false

    @ObservedObject private var cardBackSelection = CurrentTheme.shared

    var animatableData: Double {
        get { rotation }
        set { rotation = newValue }
    }

    func body(content: Content) -> some View {
        let isFaceUp = abs(rotation.remainder(dividingBy: 360)) < 90
        let isDrawn = alwaysEnlarged || cardBackSelection.drawsFronts
        content.zIndex(Double(isFaceUp && isDrawn ? -index : index))
    }
}

/// A card lying on the table that another seat put there. It comes down in that seat's deck, as it flew, and dissolves
/// into the viewer's. One already lying there when the table opens is simply the viewer's.
struct LandedCardView: View {
    private let frontImage: String
    private let ownerBack: String?
    private let cardHeight: CGFloat
    private let isInTheAir: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDown: Bool

    /// `justLanded`: the card has only now come down, so it dissolves as it first appears. `isInTheAir`: the table holds it
    /// hidden under its flight for now, and it dissolves when this clears.
    init(frontImage: String, ownerBack: String?, cardHeight: CGFloat, justLanded: Bool = false, isInTheAir: Bool = false) {
        self.frontImage = frontImage
        self.ownerBack = ownerBack
        self.cardHeight = cardHeight
        self.isInTheAir = isInTheAir
        _isDown = State(initialValue: !(justLanded || isInTheAir))
    }

    var body: some View {
        ArrivingCardView(frontImage: frontImage, ownerBack: ownerBack, isDown: isDown, cardHeight: cardHeight)
            .onAppear { if !isInTheAir { land() } }
            .onChange(of: isInTheAir) { _, inTheAir in if !inTheAir { land() } }
    }

    private func land() {
        guard !isDown else { return }
        withAnimation(ArrivingCardView.dissolve.speed(reduceMotion ? 0.66 : 1)) { isDown = true }
    }
}
