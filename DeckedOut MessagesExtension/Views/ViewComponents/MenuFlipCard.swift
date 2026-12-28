//
//  MenuFlipCard.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/6/26.
//

import SwiftUI
#if canImport(PocketPokerKit)
import PocketPokerKit
#endif

/// One physical card in the main menu's hand.
///
/// The menu is a single hand of cards that turns over in place. At rest it shows the equipped
/// theme's card back, with the centre card turned face up onto the current game; opening the theme
/// picker turns every card in that same hand over onto a theme's card back. Nothing is stacked
/// behind anything and nothing cross-fades — there is one hand, and it flips.
///
/// That only reads as a flip if a card's artwork changes at exactly the moment the card is edge-on,
/// and the only way to guarantee that in SwiftUI is to make one interpolated value responsible for
/// both. `MenuFlipCard` is `Animatable`, so SwiftUI re-runs this body on every frame of a flip with
/// the in-between values of `spin` and `menuFlip`; the rotation, which face is pointing at the
/// viewer, and which artwork that face carries all fall out of those two numbers in the same
/// evaluation. They cannot drift apart, however the flip was started or interrupted.
///
/// The design this replaced stacked a second, independent hand behind the first and swapped which
/// one was opaque at the halfway point — a cross-fade wearing a flip's clothes. Correctness there
/// depended on a wheel-level `FlipOpacity`, two more inside every card, and 21 separate rotations
/// all agreeing on when "halfway" was. They didn't: a card left mid-settle by a swipe crossed 90° a
/// beat behind the wheel it lived in and went on showing a game title card after the theme cards
/// had already begun turning in. Every card in the game hand carried a title card on its front
/// face, so *any* desync at all put the wrong artwork on screen.
struct MenuFlipCard: View, Animatable {
    /// The card's own resting turn: 0 when it is the face-up card at the centre of the fan, 180 when
    /// it is face down in the hand. Changes as the wheel is scrolled.
    var spin: Double
    /// How far the card has turned over into the theme picker. The hand goes over a card at a time
    /// (`MenuCardWheel.handTurnAnimation`), so each is at its own point of the turn.
    /// Magnitude runs 0 to 180; the *sign* is which way round the hand turns, and it is the caller's
    /// to choose (see `MenuCardWheel`, which turns the same way the header title does).
    ///
    /// Total rotation is `spin + menuFlip`, and because `spin` is always either 0 or 180, the card is
    /// exactly edge-on when this passes 90° of turn — which is what makes swapping the artwork there
    /// invisible, whichever way up the card is.
    var menuFlip: Double
    /// How far the card has turned on from the picker into the deck being previewed: 0 to -180, the same
    /// way round as `menuFlip`. The third side of the card, and edge-on at 90° for the same reason.
    var previewFlip: Double
    /// How far a theme's card back has turned over to show the joker on its other side: 0 to -180, the same
    /// way round again. Only ever the centre card's; it turns over and back on its own (`MenuCardWheel.peek`).
    var peekFlip: Double
    /// How far the card has been turned over by taps on it as a previewed deck's joker: another -180 for
    /// each, and never turned back. It says which joker is showing and nothing else — a card left the other
    /// way round once the preview is over still shows what it would have (see `body`).
    var jokerFlip: Double
    /// How many of those turns the card has made or is making: `jokerFlip` once it's there.
    let jokerTurns: Int

    /// What this slot shows while the menu is on the games side: the game on the face-up card, and
    /// `equippedBackName` on the face-down ones.
    let game: MenuGame
    /// What this slot shows once the hand has turned over into the picker — on both faces, so the
    /// card reads as one solid theme however far round it happens to be.
    let themeBackName: String
    /// The equipped theme's card back: the back of every card in the hand on the games side.
    let equippedBackName: String
    /// What this slot shows once it has turned over into a deck's preview, on both faces as a theme is —
    /// or nil if no deck has been previewed yet.
    let previewItem: DeckPreview.Item?
    let preview: DeckPreview?
    /// Whether the previewed deck's cards are enlarged (`CardFace`) rather than painted.
    let previewEnlarged: Bool
    /// The painted front a card shows while `peekFlip` has it turned over.
    let peekName: String
    let cardHeight: CGFloat
    /// How far the hand rotates this card on screen, in degrees, for its shadow to fall straight down all the same.
    let lean: Double

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { AnimatablePair(AnimatablePair(spin, menuFlip), AnimatablePair(previewFlip, AnimatablePair(peekFlip, jokerFlip))) }
        set {
            spin = newValue.first.first
            menuFlip = newValue.first.second
            previewFlip = newValue.second.first
            peekFlip = newValue.second.second.first
            jokerFlip = newValue.second.second.second
        }
    }

    var body: some View {
        let ownRotation = spin + menuFlip + previewFlip + peekFlip
        let rotation = ownRotation + jokerFlip
        // Which way the card is facing, read off the live rotation rather than off the state that
        // asked for it — the two are the same number here, which is the entire point.
        let facingFront = abs(rotation.remainder(dividingBy: 360)) < 90
        // Which of its faces that is. The joker's turns are left out, as they swap the two over: they're
        // whole half turns once made, so both of these still change on the one frame, edge-on.
        let isFront = abs(ownRotation.remainder(dividingBy: 360)) < 90
        // Whether the card has turned far enough that its artwork belongs to the picker. It's
        // edge-on at this crossing, so nothing is on screen to see the swap happen. Measured on
        // the magnitude, so which way the hand turns is purely `menuFlip`'s sign to decide.
        let showsThemes = abs(menuFlip) >= 90

        Group {
            if facingFront {
                face(showsThemes: showsThemes, isFront: isFront)
            } else {
                face(showsThemes: showsThemes, isFront: isFront)
                    // The card is turned away from us, so its artwork would be drawn mirrored —
                    // turn the artwork itself back round to cancel that out.
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
        }
        // No foil on a card part way over: the turn's too quick for it to do anything but flash.
        .hidesCardFoil(abs(rotation.remainder(dividingBy: 180)) > 0.5)
        .frame(height: cardHeight)
        .rotation3DEffect(.degrees(rotation), axis: (x: 0, y: 1, z: 0))
        .background { CardShadow(cardHeight: cardHeight, turn: rotation, lean: lean) }
    }

    @ViewBuilder
    private func face(showsThemes: Bool, isFront: Bool) -> some View {
        if abs(previewFlip) >= 90, let preview, let previewItem {
            previewFace(previewItem, of: preview)
        } else if isFront && showsThemes && abs(peekFlip) >= 90 {
            // Unlike a theme or a deck's card this is on the one face only, so a card swiped out of the
            // middle while it's turned over shows its back again just by turning face down.
            paintedFront(peekName)
        } else if showsThemes || (!isFront && abs(peekFlip) > 1) {
            // The second case is the picker closing on a card that's turned over: it goes all the way round
            // to its game, and is still the same card when its back comes past.
            // In the picker only the centre card — the theme being looked at — catches the light; on
            // the games side the whole hand of equipped backs has its foil.
            cardImage(themeBackName, foil: abs(spin) < 90)
        } else if isFront {
            Image(uiImage: game.logoImage)
                .resizable()
                .aspectRatio(0.7, contentMode: .fit)
        } else {
            cardImage(equippedBackName, foil: true)
        }
    }

    @ViewBuilder
    private func previewFace(_ item: DeckPreview.Item, of preview: DeckPreview) -> some View {
        switch item {
        case .card(let card, _) where previewEnlarged:
            FittedCardFace(card: card, style: preview.faceStyle)
        case .card(_, let name):
            paintedFront(name)
        case .joker(let name, let other):
            // The other one until the card is edge-on for the last time on its way round to this one.
            let isTurned = (Int((abs(jokerFlip) / 180).rounded()) - jokerTurns).isMultiple(of: 2)
            paintedFront(isTurned ? name : other)
        }
    }

    private func paintedFront(_ name: String) -> some View {
        Image(name)
            .resizable()
            .aspectRatio(0.7, contentMode: .fit)
    }

    private func cardImage(_ name: String, foil: Bool) -> some View {
        Image(name, bundle: .kit)
            .resizable()
            .aspectRatio(0.7, contentMode: .fit)
            .cardFoil(foil ? name : nil)
    }
}
