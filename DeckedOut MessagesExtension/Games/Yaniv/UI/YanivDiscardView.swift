//
//  YanivDiscardView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/29/26.
//

import SwiftUI

/// The middle of the table: the deck with its count on the left, the play on top of the pile fanned on the right
/// so both its first and last card show (SPEC §5: those two are the ones the next player may take).
///
/// It is also where the player says where their new card comes from: once the raised cards make a discard, a tap
/// on the deck or on an end card of the play chooses it, and a second tap takes the choice back.
struct YanivDiscardView: View {
    @EnvironmentObject var game: YanivManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motionSpeed: Double { reduceMotion ? 0.66 : 1.0 } //animations should run at 2/3 speed when "Reduce Motion" is enabled

    let maxCardHeight: CGFloat
    var hiddenCardIDs: Set<Int> = []  // in flight
    var stockEffect: YanivStockEffect = YanivStockEffect()  // `.stockReshuffled`'s shimmer
    let onAnchor: (YanivFrameSlot, CribbageCardAnchor) -> Void

    private var table: YanivTable { game.displayTable }
    private var isChoosing: Bool { game.canChooseDrawSource }

    var body: some View {
        GeometryReader { geo in
            let stockWidth = maxCardHeight * 0.7 + 22
            let fanWidth = max(geo.size.width - stockWidth - 8, 1)

            HStack(spacing: 8) {
                stock
                    .frame(width: stockWidth)
                discardFan(width: fanWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: isChoosing)
        .animation(.easeInOut(duration: 0.2).speed(motionSpeed), value: game.pendingSource)
    }

    // MARK: The play on the pile

    private static let tapWidth: CGFloat = 44

    /// Only the ends of a play can be taken, and the next card lies over the first one: they lie far enough apart that
    /// what shows of the first is wide enough to tap, as far as the pile's room allows. Where the cards are small they
    /// take taps in the empty felt beside the pile as well.
    private func discardFan(width: CGFloat) -> some View {
        let cards = table.lastPlay
        let cardWidth = maxCardHeight * 0.7
        let backName = game.lastPlayBackName //an opponent's play lands in that opponent's deck, as it flew in, and turns into the viewer's
        let step: CGFloat = {
            guard cards.count > 1 else { return cardWidth }
            let comfortable = max(cardWidth * 0.8, min(Self.tapWidth, cardWidth))
            let fitting = (width - cardWidth) / CGFloat(cards.count - 1)
            return min(comfortable, fitting)
        }()
        let besidePile = max(0, width - cardWidth - step * CGFloat(max(cards.count - 1, 0))) / 2 + 4 //with half of the gap before the deck
        let firstReach = min(besidePile, max(0, Self.tapWidth - step))
        let lastReach = min(besidePile, max(0, Self.tapWidth - cardWidth))

        return YanivDealt(deal: table.roundNumber) { isDealing in
            HStack(spacing: step - cardWidth) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    let source = game.pickupSource(for: card)
                    let isChosen = source != nil && game.pendingSource == source
                    let isOffered = isChoosing && source != nil
                    let showing = index < cards.count - 1 ? step : cardWidth
                    let before = index == 0 ? firstReach : 0
                    let after = index == cards.count - 1 ? lastReach : 0

                    LandedCardView(frontImage: card.imageName, ownerBack: backName, cardHeight: maxCardHeight, isInTheAir: hiddenCardIDs.contains(card.id))
                        .frame(width: cardWidth, height: maxCardHeight)
                        .brightness(isChoosing && source == nil ? -0.25 : 0) //a card in the middle of the play can't be taken
                        .overlay { choiceOutline(isOffered: isOffered, isChosen: isChosen, cardHeight: maxCardHeight, covered: cardWidth - showing) }
                        .shadow(color: .black.opacity(0.3), radius: 4)
                        .contentShape(Rectangle().size(width: before + cardWidth + after, height: maxCardHeight).offset(x: -before)) // before the rise, so a tap lands on the card where it is drawn
                        .onTapGesture { location in
                            // On the narrowest screens five cards lie closer than a finger is wide. The near edge of
                            // the second one, which can't be taken itself, then counts for the first.
                            let isFirstCards = index == 1 && location.x < Self.tapWidth - step - firstReach
                            guard let source = source ?? (isFirstCards ? .pickupFirst : nil) else { return }
                            game.chooseDrawSource(source)
                        }
                        .offset(y: isChosen ? -maxCardHeight * 0.1 : 0)
                        .opacity(hiddenCardIDs.contains(card.id) ? 0 : 1)
                        .zIndex(Double(index))
                        .reportsCribbageAnchor(height: maxCardHeight) { onAnchor(.discardCard(card.id), $0) }
                        .transition(.identity) //a flying card is already on this spot when it lands
                        .modifier(CribbageDealEntrance(index: index, isDealing: isDealing)) //the card a round starts with deals in with the hands; a discard lands as a flight
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: YanivManager.cardName(card)))
                        .accessibilityValue(isChosen ? Text("Selected", comment: "Yaniv VoiceOver value for the deck or the discarded card chosen as where this turn's new card comes from") : Text(verbatim: ""))
                        .accessibilityHint(isOffered ? Text(verbatim: YanivManager.takeText(card)) : Text(verbatim: ""))
                        .accessibilityAddTraits(isOffered ? .isButton : [])
                        .accessibilityAction {
                            guard let source else { return }
                            game.chooseDrawSource(source)
                        }
                }
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.82).speed(motionSpeed), value: cards.map(\.id))
        .frame(maxWidth: .infinity, alignment: .center)
    }

    /// The ring that says a card (or the deck) can be tapped to draw from, and the mark on the one that was. The mark
    /// stands at the corner of what shows of the card: `covered` is the width that the next card lies over.
    @ViewBuilder
    private func choiceOutline(isOffered: Bool, isChosen: Bool, cardHeight: CGFloat, covered: CGFloat = 0) -> some View {
        if isChosen {
            CardOutline()
                .strokeBorder(Color.green, lineWidth: 3)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: cardHeight * 0.26, weight: .bold))
                        .foregroundStyle(.white, .green)
                        .offset(x: covered > 0 ? -covered : cardHeight * 0.07, y: -cardHeight * 0.07)
                }
        } else if isOffered {
            CardOutline()
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
        }
    }

    // MARK: Deck
    private var stock: some View {
        let cardHeight = maxCardHeight
        let cardWidth = cardHeight * 0.7
        let count = table.stock.count
        let back = CurrentTheme.existingBackName(game.cardBack(forSeat: game.viewerSeat))
        let isChosen = game.pendingSource == .stock

        return VStack(spacing: 4) {
            ZStack {
                if count > 0 {
                    ForEach(0..<min(4, max(1, (count + 9) / 10)), id: \.self) { layer in
                        CrossfadingBackImage(name: back)
                            .frame(width: cardWidth, height: cardHeight)
                            .offset(x: CGFloat(-layer) * 2, y: CGFloat(-layer) * 2)
                            .shadow(radius: layer == 0 ? 4 : 1)
                    }
                } else {
                    CardOutline()
                        .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .frame(width: cardWidth, height: cardHeight)
                }
                Color.clear
                    .frame(width: cardWidth, height: cardHeight)
                    .overlay { choiceOutline(isOffered: isChoosing, isChosen: isChosen, cardHeight: cardHeight) }
                    .reportsCribbageAnchor(height: cardHeight) { onAnchor(.stock, $0) }
            }
            .brightness(stockEffect.glow * 0.4)
            .frame(width: cardWidth + 8, height: cardHeight + 8)

            Text(verbatim: "\(count)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.white.opacity(0.14)))
                .opacity(count > 0 ? 1 : 0) //the outline says that the deck has run out
        }
        .contentShape(Rectangle())
        .onTapGesture { game.chooseDrawSource(.stock) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: YanivManager.cardsLabel(String(localized: "Deck", comment: "Voice Control label for drawing a card from the deck"), count)))
        .accessibilityValue(isChosen ? Text("Selected", comment: "Yaniv VoiceOver value for the deck or the discarded card chosen as where this turn's new card comes from") : Text(verbatim: ""))
        .accessibilityInputLabels([Text("Deck", comment: "Voice Control label for drawing a card from the deck")])
        .accessibilityHint(isChoosing ? Text(verbatim: YanivManager.drawFromDeckText) : Text(verbatim: ""))
        .accessibilityAddTraits(isChoosing ? .isButton : [])
        .accessibilityAction { game.chooseDrawSource(.stock) }
    }
}
