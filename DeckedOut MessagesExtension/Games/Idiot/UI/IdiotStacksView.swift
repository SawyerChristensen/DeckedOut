//
//  IdiotStacksView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/25/26.
//

import SwiftUI

/// The physical 3+3 stack (SPEC §5): three face-down cards, each with a face-up card resting on top of it. Used
/// full-size and interactive for the viewer's own zone, and scaled down and non-interactive inside each opponent's
/// plate. **Every seat's `faceUp` is visible; `faceDown` never shows its face (until `revealFaceDown`).**
///
/// Idiot centres the face-up row as it shrinks. Vändtia (`faceUpSlots`) keeps each face-up card on its own slot, since
/// playing it turns up the card underneath, which then lies face up where it was.
///
/// The viewer's own stack is six controls for VoiceOver and Voice Control, one per card, each of which does what a
/// tap on it does. An opponent's is read as part of its plate.
struct IdiotStacksView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 }

    let isViewer: Bool               // picks player* vs opponent* frame slots, and whether the cards are controls
    let seat: Int
    let faceDown: [Card?]            // 3 slots; nil = that slot's card was already taken
    let faceUp: [Card]               // shrinks as they're played; up to 3
    var faceUpSlots: [Int]? = nil    // Vändtia: the slot each face-up card sits on, parallel to `faceUp`
    let backName: String
    let cardHeight: CGFloat
    var activeZone: IdiotZone? = nil          // the zone `seat` currently plays from, highlighted
    var revealFaceDown: Bool = false          // game over: flip every remaining face-down card up
    var selectedFaceUpIDs: Set<Int> = []
    var dimmedFaceUpIDs: Set<Int> = []
    var hiddenFaceUpIDs: Set<Int> = []        // in flight
    var hiddenFaceDownIndices: Set<Int> = []  // a flipped blind card in flight
    var onAnchor: ((IdiotFrameSlot, IdiotCardAnchor) -> Void)? = nil
    var onTapFaceUp: ((Card) -> Void)? = nil
    var onTapFaceDown: ((Int) -> Void)? = nil

    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var slotSpacing: CGFloat { cardWidth * 0.18 }
    private var totalWidth: CGFloat { cardHeight * Self.widthPerCardHeight }
    /// A card with its half of the gaps beside it: at a full table, drawn smaller still for a small phone, the cards alone
    /// are narrower than a finger needs.
    private var tapShape: some Shape { IdiotCardTapShape(aside: slotSpacing / 2) }

    /// The stack's width for each point of card height: three cards and the two gaps between them.
    static let widthPerCardHeight = IdiotTableLayout.stackWidthPerCardHeight
    /// The stack's height for each point of card height: a card, and the lift of the cards that cover it.
    static let heightPerCardHeight = IdiotTableLayout.stackHeightPerCardHeight
    /// How far a face-up card sits above the card under it; the face-down cards fill the frame's bottom, so the
    /// face-up row starts at its top and nothing spills out of the frame.
    private var coverLift: CGFloat { cardHeight * 0.12 }

    var body: some View {
        ZStack {
            if let faceUpSlots {
                slottedRow(faceUpSlots)
            } else {
                faceDownRow.offset(y: coverLift)
                faceUpRow.offset(y: -coverLift)
            }
        }
        .frame(width: totalWidth, height: cardHeight * Self.heightPerCardHeight)
        .accessibilityElement(children: .contain)
    }

    private var faceDownRow: some View {
        HStack(spacing: slotSpacing) {
            ForEach(Array(faceDown.enumerated()), id: \.offset) { index, card in
                faceDownSlot(index: index, card: card)
            }
        }
    }

    /// Vändtia: each slot is its face-down card with the face-up card that covers it, or the turned-up card lying in
    /// the face-down card's place once its cover has been played.
    private func slottedRow(_ slots: [Int]) -> some View {
        HStack(spacing: slotSpacing) {
            ForEach(0..<3, id: \.self) { slot in
                let downCard = faceDown.indices.contains(slot) ? faceDown[slot] : nil
                ZStack {
                    faceDownSlot(index: slot, card: downCard)
                        .offset(y: coverLift)
                    if let index = slots.firstIndex(of: slot), faceUp.indices.contains(index) {
                        faceUpCard(faceUp[index])
                            .offset(y: downCard != nil ? -coverLift : coverLift)
                    }
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: faceUp.map(\.id))
    }

    @ViewBuilder
    private func faceDownSlot(index: Int, card: Card?) -> some View {
        let isActive = activeZone == .faceDown && card != nil
        ZStack {
            CardOutline()
                .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(width: cardWidth, height: cardHeight)
            if let card {
                CardView(frontImage: card.imageName, backImageName: backName, cardHeight: cardHeight, rotation: revealFaceDown ? 0 : 180)
                    .frame(width: cardWidth, height: cardHeight)
                    .shadow(color: isActive ? Color.white.opacity(0.5) : .black.opacity(0.3), radius: isActive ? 8 : 4)
                    .opacity(hiddenFaceDownIndices.contains(index) ? 0 : 1)
                    .reportsIdiotAnchor(height: cardHeight) { anchor in
                        onAnchor?(isViewer ? .playerBlind(index) : .opponentBlind(seat: seat, index: index), anchor)
                    }
            }
        }
        .contentShape(tapShape)
        .onTapGesture { if card != nil { onTapFaceDown?(index) } }
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: isActive)
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(card == nil || !isViewer)
        .accessibilityLabel(faceDownLabel(index: index, card: card))
        .accessibilityAddTraits(isActive ? .isButton : [])
        .accessibilityAction { if card != nil { onTapFaceDown?(index) } }
    }

    /// A face-down card says only where it lies, until the end of the game turns it over.
    private func faceDownLabel(index: Int, card: Card?) -> Text {
        if revealFaceDown, let card { return Text(verbatim: IdiotManager.cardName(card)) }
        return Text("Face-down card \(index + 1)", comment: "Idiot VoiceOver and Voice Control label for one of the player's three face-down cards. %lld is its position from the left, 1-3")
    }

    private var faceUpRow: some View {
        HStack(spacing: slotSpacing) {
            ForEach(faceUp) { card in
                faceUpCard(card)
            }
        }
        .frame(width: totalWidth) // keeps the row centred as `faceUp` shrinks
        .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: faceUp.map(\.id))
    }

    private func faceUpCard(_ card: Card) -> some View {
        let isDimmed = dimmedFaceUpIDs.contains(card.id)
        let isSelected = selectedFaceUpIDs.contains(card.id)
        let isActive = activeZone == .faceUp && !isDimmed // the row in play (or open to a swap) glows, as the face-down row does
        let name = IdiotManager.cardName(card)
        return CardView(frontImage: card.imageName, cardHeight: cardHeight)
            .frame(width: cardWidth, height: cardHeight)
            .brightness(isDimmed ? -0.25 : 0)
            .shadow(color: isActive ? Color.white.opacity(0.45) : .black.opacity(0.28), radius: isActive ? 7 : 5)
            .contentShape(tapShape) //before the card is raised, so it goes up with it
            .onTapGesture { onTapFaceUp?(card) }
            .offset(y: isSelected ? -cardHeight * 0.14 : 0)
            .opacity(hiddenFaceUpIDs.contains(card.id) ? 0 : 1)
            .reportsIdiotAnchor(offset: CGSize(width: 0, height: isSelected ? -cardHeight * 0.14 : 0), height: cardHeight) { anchor in
                onAnchor?(isViewer ? .playerUp(card.id) : .opponentUp(seat: seat, index: faceUp.firstIndex(of: card) ?? 0), anchor)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.75).speed(motionSpeed), value: isSelected)
            .animation(.spring(response: 0.4, dampingFraction: 0.75).speed(motionSpeed), value: isActive)
            .accessibilityElement(children: .ignore)
            .accessibilityHidden(!isViewer)
            .accessibilityLabel(Text(verbatim: IdiotManager.labeled(IdiotManager.faceUpText, name)))
            .accessibilityValue(faceUpAccessibilityValue(isDimmed: isDimmed, isSelected: isSelected))
            .accessibilityInputLabels([Text(verbatim: name), Text(verbatim: "\(card.rank.localizedName) \(card.suit.localizedName)")])
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onTapFaceUp?(card) }
    }

    private func faceUpAccessibilityValue(isDimmed: Bool, isSelected: Bool) -> Text {
        if isSelected { return Text("Selected", comment: "Idiot VoiceOver value for the face-up or hand card currently raised to play or swap") }
        if isDimmed { return Text("Can't play this card", comment: "Idiot VoiceOver value for a face-up card that isn't allowed on the current pile") }
        return Text(verbatim: "")
    }
}
