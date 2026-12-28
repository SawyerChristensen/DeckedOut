//
//  CribbageTableCenterView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// Deck with the starter turned up on top of it (left), the cards of the current count with its total (centre), the crib (right).
struct CribbageTableCenterView: View {
    @EnvironmentObject var game: CribbageManager

    let cardHeight: CGFloat
    let fadingPile: [Card]  // the count's cards, still drawn while they fade out after a reset
    let pileFadeOut: Bool
    let cardsComing: Int    // played cards in the air, which the pile already makes room for
    let pileGlows: Bool     // a card is raised and ready to play
    let cribGlows: Bool     // the selected cards can go to the crib
    let onAnchor: (CribbageAnchorSlot, CribbageCardAnchor) -> Void
    let onPileTap: () -> Void
    let onCribTap: () -> Void

    /// The crib's caption: as large as its longest line can be with the side of the table right beside it.
    @ScaledMetric(relativeTo: .subheadline) private var scaledCaptionSize = CribbageTableCenterView.captionSize
    static let captionSize: CGFloat = 15
    private static let largestCaption: CGFloat = 19
    /// "Left Opponent's Crib" and its translations don't fit one line of the crib's width at a size anyone can read, and
    /// at larger text sizes some of them need a third.
    static func captionLines(size: CGFloat) -> Int { size > 16 ? 3 : 2 }

    private var table: CribbageTable { game.displayTable }
    @State private var hasAppeared = false //cards already lying when the table opens are simply there; later ones land
    private var cardWidth: CGFloat { cardHeight * 0.7 }
    /// How far a stack's top card lies from its lowest, up and to the left: three cards further, two points each.
    static let stackRise: CGFloat = 6
    static let edge: CGFloat = 6 // between the stacks and the sides of the table
    private static let gap: CGFloat = 6  // between a stack and the pile's space

    /// What the deck, and across from it the crib, takes of the table's width; the pile has what is between them.
    static func sideWidth(cardHeight: CGFloat) -> CGFloat { edge + stackRise + cardHeight * 0.7 + gap }

    /// The height of every card on a table this wide: the deck, the count and the crib stand side by side without touching,
    /// and a count of five shows each of its ranks between the other two. Wide phones reach the size the cards have in the
    /// other games, and no table goes past it.
    static func cardHeight(across width: CGFloat) -> CGFloat {
        let sides = 2 * (edge + stackRise + gap)
        return min(HandMetrics.fullHeight, max(60, ((width - sides) / (3 + 4 * paintedCorner) / 0.7).rounded(.down))) //a view not laid out yet has no width
    }

    // This view is as tall as its cards, which is what the eye measures the table's gaps from. The count over the pile
    // and the caption under the crib hang out into those gaps, which are never smaller than this (`CribbageGameView`).
    static let roomForCount: CGFloat = 36
    static let roomForCaption: CGFloat = 44 //two lines at the default text size

    var body: some View {
        HStack(alignment: .top, spacing: Self.gap) {
            deckAndStarter
            pile
                .frame(maxWidth: .infinity)
            crib
        }
        .padding(.top, Self.stackRise)
        .padding(.horizontal, Self.edge)
        .onAppear { hasAppeared = true }
    }

    /// The back the dealer's stacks show; also themes a starter as it turns over, before it becomes the viewer's.
    private var dealerBackName: String? {
        table.dealer == game.mySeat ? nil : game.cardBack(forSeat: table.dealer)
    }

    // MARK: Deck and starter
    private var deckAndStarter: some View {
        let stackBack = game.cardBack(forSeat: table.dealer)
        let top = CGSize(width: -Self.stackRise, height: -Self.stackRise)

        return ZStack {
            ForEach(0..<4, id: \.self) { layer in
                CrossfadingBackImage(name: CurrentTheme.existingBackName(stackBack))
                    .frame(width: cardWidth, height: cardHeight)
                    .offset(x: CGFloat(-layer) * 2, y: CGFloat(-layer) * 2)
                    .shadow(radius: layer == 3 ? 1 : 4)
            }
            .accessibilityHidden(true)

            Color.clear
                .frame(width: cardWidth, height: cardHeight)
                .reportsCribbageAnchor(offset: top, height: cardHeight) { onAnchor(.deck, $0) }
                .reportsCribbageAnchor(offset: CGSize(width: top.width - 2, height: top.height - 2), height: cardHeight) { onAnchor(.starter, $0) }

            if let starter = table.starter {
                LandedCardView(frontImage: starter.imageName, ownerBack: dealerBackName, cardHeight: cardHeight, justLanded: hasAppeared)
                    .id(starter.id)
                    .frame(width: cardWidth, height: cardHeight)
                    .shadow(color: .black.opacity(0.35), radius: 2)
                    .offset(x: top.width - 2, y: top.height - 2) //the next card up: it is turned over where it lies, on the deck
                    .transition(.identity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: CribbageManager.starterLabel(starter)))
            }
        }
        .padding(.leading, Self.stackRise)
    }

    // MARK: Pile

    // Every rank on the count has to be readable, enlarged cards included: a run is made of the covered ones. And the
    // pile stays between the deck and the crib, over neither. The table's cards are sized for a count of five
    // (`cardHeight(across:)`); a longer one, which takes a run of low cards, is drawn smaller to keep its corners in sight.
    @ObservedObject private var theme = CurrentTheme.shared
    private static let paintedCorner: CGFloat = 0.21  // how much of a covered card's width its rank and suit take
    private static let enlargedCorner: CGFloat = 0.3
    private static let widestPart: CGFloat = 0.42     // how much of a covered card shows where there is room
    private var corner: CGFloat { theme.drawsFronts ? Self.enlargedCorner : Self.paintedCorner }

    /// The size of the pile's cards against the table's others, when it holds `count` across a space `width` wide.
    private func pileScale(of count: Int, in width: CGFloat) -> CGFloat {
        min(1, width / (cardWidth * (1 + CGFloat(max(count, 1) - 1) * corner)))
    }

    /// The middle of the pile's card `index` when it holds `count`: they lie in the middle of the table, under their count.
    private func slotX(_ index: Int, of count: Int, in width: CGFloat) -> CGFloat {
        guard count > 1 else { return width / 2 }
        let card = cardWidth * pileScale(of: count, in: width)
        let step = min(card * Self.widestPart, (width - card) / CGFloat(count - 1))
        return width / 2 + (CGFloat(index) - CGFloat(count - 1) / 2) * step
    }

    private var pile: some View {
        GeometryReader { geo in
            let cards = table.countCards
            let places = cards.count + cardsComing
            let midY = cardHeight / 2
            let slotCenter: (Int, Int) -> CGPoint = { CGPoint(x: slotX($0, of: $1, in: geo.size.width), y: midY) }
            let origin = geo.frame(in: .named(CribbageSpace.name)).origin
            // Where the next card lies, and how large, once it is one of the pile's: the others move over while it flies in.
            let nextAnchor = CribbageCardAnchor(center: CGPoint(x: origin.x + slotCenter(cards.count, cards.count + 1).x, y: origin.y + midY), height: cardHeight * pileScale(of: cards.count + 1, in: geo.size.width))
            let centerAnchor = CribbageCardAnchor(center: CGPoint(x: origin.x + geo.size.width / 2, y: origin.y + midY), height: cardHeight)

            ZStack(alignment: .topLeading) {
                if let discardHint {
                    // The pile's space is free until the play starts, and wide enough for the hint in every language.
                    Text(verbatim: discardHint)
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineLimit(5)
                        .minimumScaleFactor(0.6)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .frame(width: geo.size.width + Self.gap, height: cardHeight) //half of the gap on either side is still clear of the cards
                        .position(x: geo.size.width / 2, y: midY) //level with the cards on either side
                } else if cards.isEmpty && fadingPile.isEmpty {
                    CardOutline()
                        .strokeBorder(Color.white.opacity(pileGlows ? 0.6 : 0.2), lineWidth: 2)
                        .frame(width: cardWidth, height: cardHeight)
                        .position(slotCenter(0, 1))
                }

                ForEach(Array(fadingPile.enumerated()), id: \.element.id) { index, card in
                    pileCard(card, scale: pileScale(of: fadingPile.count, in: geo.size.width), justLanded: false)
                        .position(slotCenter(index, fadingPile.count))
                        .offset(x: pileFadeOut ? cardWidth * 0.5 : 0)
                        .opacity(pileFadeOut ? 0 : 1)
                }

                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    pileCard(card, scale: pileScale(of: places, in: geo.size.width), justLanded: hasAppeared)
                        .shadow(color: .black.opacity(0.3), radius: 3)
                        .position(slotCenter(index, places))
                        .transition(.identity) //the flying card is already on this spot when it lands
                }

                if !cards.isEmpty { //a count of nothing needs no saying
                    Text(verbatim: table.count.formatted())
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                        .contentTransition(.numericText(value: Double(table.count)))
                        .position(x: geo.size.width / 2, y: -23) //in the gap over the cards, clear of them but nearer to them than to the board
                        .transition(.opacity)
                }
            }
            .shadow(color: pileGlows ? .white.opacity(0.7) : .clear, radius: pileGlows ? 10 : 0)
            .contentShape(Rectangle())
            .onTapGesture { onPileTap() }
            .onAppear {
                onAnchor(.pileNext, nextAnchor)
                onAnchor(.pileCenter, centerAnchor)
            }
            .onChange(of: [nextAnchor, centerAnchor]) { _, anchors in
                onAnchor(.pileNext, anchors[0])
                onAnchor(.pileCenter, anchors[1])
            }
        }
        .frame(height: cardHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: pileLabel))
        .accessibilityHint(pileGlows ? Text("Plays the raised card.", comment: "Cribbage VoiceOver hint on the pegging pile when a card is raised to be played") : Text(verbatim: ""))
        .accessibilityAddTraits(pileGlows ? .isButton : [])
        .accessibilityAction { onPileTap() }
    }

    private func pileCard(_ card: Card, scale: CGFloat, justLanded: Bool) -> some View {
        LandedCardView(frontImage: card.imageName, ownerBack: backName(forPlayedCard: card), cardHeight: cardHeight * scale, justLanded: justLanded)
            .frame(width: cardWidth * scale, height: cardHeight * scale)
    }

    /// What the viewer is asked to pick for the crib, while they still can (their turn to discard or not).
    private var discardHint: String? {
        game.canSelectCribCards ? game.discardHint : nil
    }

    private var pileLabel: String {
        if let discardHint { return discardHint }
        if let last = table.countCards.last {
            return String(localized: "Count \(table.count). Last card: \(CribbageManager.cardName(last)).", comment: "Cribbage VoiceOver label for the pegging pile. %lld is the running count, %@ the most recent card")
        }
        return String(localized: "Count \(table.count).", comment: "Cribbage VoiceOver label for the empty pegging pile. %lld is the running count")
    }

    /// The deck a played card came from: it lands in that look, matching the card that flew in, and turns into the viewer's.
    private func backName(forPlayedCard card: Card) -> String? {
        guard let seat = table.playedCards.firstIndex(where: { $0.contains(card) }), seat != game.mySeat else { return nil }
        return game.cardBack(forSeat: seat)
    }

    // MARK: Crib
    private static let cribLayers = 4 //one for each of its cards

    /// Where the crib's card `index` lies from its lowest, and the shadow it casts there.
    static func cribLayer(_ index: Int) -> (offset: CGSize, shadow: CGFloat) {
        let layer = min(index, cribLayers - 1)
        return (CGSize(width: CGFloat(-layer) * 2, height: CGFloat(-layer) * 2), layer == 0 ? 3 : 1)
    }

    private var crib: some View {
        let stackBack = CurrentTheme.existingBackName(game.cardBack(forSeat: table.dealer))
        let caption = min(scaledCaptionSize, Self.largestCaption)

        return VStack(spacing: 4) {
            ZStack {
                if table.crib.isEmpty {
                    CardOutline()
                        .strokeBorder(Color.white.opacity(0.2), lineWidth: 2)
                        .frame(width: cardWidth, height: cardHeight)
                }
                ForEach(0..<min(table.crib.count, Self.cribLayers), id: \.self) { layer in
                    CrossfadingBackImage(name: stackBack)
                        .frame(width: cardWidth, height: cardHeight)
                        .offset(Self.cribLayer(layer).offset)
                        .shadow(radius: Self.cribLayer(layer).shadow)
                        .transition(.identity)
                }
            }
            .frame(width: cardWidth, height: cardHeight)
            .shadow(color: cribGlows ? .white.opacity(0.85) : .clear, radius: cribGlows ? 12 : 0)
            .reportsCribbageAnchor(height: cardHeight) { onAnchor(.crib, $0) }
            .padding(.leading, Self.stackRise) //as wide as the deck's across the table, and clear of a long count

            Text(verbatim: game.cribTitle(table.dealer))
                .font(.system(size: caption, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .multilineTextAlignment(.center)
                .lineLimit(Self.captionLines(size: caption))
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, -3) //wider than the crib: there is only felt on either side of it
                .opacity(game.waitingForPlayers || (game.displayIsGameOver && game.mySeat != nil) ? 0 : 1) //nobody has a crib yet, or the win card would leave half of this showing
        }
        .frame(width: cardWidth + Self.stackRise)
        .contentShape(Rectangle())
        .onTapGesture { onCribTap() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: CribbageManager.cardsLabel(game.cribTitle(table.dealer), table.crib.count)))
        .accessibilityAddTraits(cribGlows ? .isButton : [])
        .accessibilityAction { onCribTap() }
        .frame(height: cardHeight, alignment: .top) //the caption hangs from it
    }
}
