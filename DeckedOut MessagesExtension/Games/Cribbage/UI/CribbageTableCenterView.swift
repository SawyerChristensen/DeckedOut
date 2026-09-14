//
//  CribbageTableCenterView.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/11/26.
//

import SwiftUI

/// Deck with the starter on top (left), the cards of the current count with its total (centre), the crib (right).
struct CribbageTableCenterView: View {
    @EnvironmentObject var game: CribbageManager

    let cardHeight: CGFloat
    let fadingPile: [Card]  // the count's cards, still drawn while they fade out after a reset
    let pileFadeOut: Bool
    let pileGlows: Bool     // a card is raised and ready to play
    let cribGlows: Bool     // the selected cards can go to the crib
    let onAnchor: (CribbageAnchorSlot, CribbageCardAnchor) -> Void
    let onPileTap: () -> Void
    let onCribTap: () -> Void

    private var table: CribbageTable { game.displayTable }
    private var cardWidth: CGFloat { cardHeight * 0.7 }
    private var badgeSpace: CGFloat { 26 }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            deckAndStarter
                .padding(.top, badgeSpace)
            pile
                .frame(maxWidth: .infinity)
            crib
                .padding(.top, badgeSpace)
        }
        .padding(.horizontal, 16)
    }

    /// The back the dealer's stacks show; also themes a turned starter so it matches the deck it came from.
    private var dealerBackName: String? {
        table.dealer == game.mySeat ? nil : game.cardBack(forSeat: table.dealer)
    }

    // MARK: Deck and starter
    private var deckAndStarter: some View {
        let starterOffset = CGSize(width: cardWidth * 0.5, height: cardHeight * 0.1)
        let stackBack = game.cardBack(forSeat: table.dealer)

        return ZStack(alignment: .topLeading) {
            ForEach(0..<4, id: \.self) { layer in
                CrossfadingBackImage(name: CurrentTheme.existingBackName(stackBack))
                    .frame(width: cardWidth, height: cardHeight)
                    .offset(x: CGFloat(-layer) * 2, y: CGFloat(-layer) * 2)
                    .shadow(radius: layer == 3 ? 1 : 4)
            }
            .accessibilityHidden(true)

            Color.clear
                .frame(width: cardWidth, height: cardHeight)
                .reportsCribbageAnchor(offset: CGSize(width: -6, height: -6), height: cardHeight) { onAnchor(.deck, $0) }
                .reportsCribbageAnchor(offset: starterOffset, height: cardHeight) { onAnchor(.starter, $0) }

            if let starter = table.starter {
                CardView(frontImage: starter.imageName, backImageName: dealerBackName, cardHeight: cardHeight)
                    .frame(width: cardWidth, height: cardHeight)
                    .shadow(color: .black.opacity(0.35), radius: 4)
                    .offset(starterOffset)
                    .transition(.identity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: CribbageManager.starterLabel(starter)))
            }
        }
        .frame(width: cardWidth + starterOffset.width + 6, height: cardHeight + starterOffset.height + 6, alignment: .topLeading)
    }

    // MARK: Pile
    private var pile: some View {
        GeometryReader { geo in
            let cards = table.countCards
            // Room for 8 cards at ~35% showing, centred; longer counts squeeze to fit.
            let capacity = max(8, cards.count + 1, fadingPile.count)
            let step = min(cardWidth * 0.35, max(0, (geo.size.width - cardWidth) / CGFloat(capacity - 1)))
            let originX = max(0, (geo.size.width - cardWidth - CGFloat(capacity - 1) * step) / 2)
            let midY = badgeSpace + cardHeight / 2
            let slotCenter: (Int) -> CGPoint = { CGPoint(x: originX + cardWidth / 2 + CGFloat($0) * step, y: midY) }
            let origin = geo.frame(in: .named(CribbageSpace.name)).origin
            let nextAnchor = CribbageCardAnchor(center: CGPoint(x: origin.x + slotCenter(cards.count).x, y: origin.y + midY), height: cardHeight)
            let centerAnchor = CribbageCardAnchor(center: CGPoint(x: origin.x + geo.size.width / 2, y: origin.y + midY), height: cardHeight)

            ZStack(alignment: .topLeading) {
                if cards.isEmpty && fadingPile.isEmpty {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.white.opacity(pileGlows ? 0.6 : 0.2), lineWidth: 2)
                        .frame(width: cardWidth, height: cardHeight)
                        .position(slotCenter(0))
                }

                ForEach(Array(fadingPile.enumerated()), id: \.element.id) { index, card in
                    CardView(frontImage: card.imageName, backImageName: backName(forPlayedCard: card), cardHeight: cardHeight)
                        .frame(width: cardWidth, height: cardHeight)
                        .position(slotCenter(index))
                        .offset(x: pileFadeOut ? cardWidth * 0.5 : 0)
                        .opacity(pileFadeOut ? 0 : 1)
                }

                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    CardView(frontImage: card.imageName, backImageName: backName(forPlayedCard: card), cardHeight: cardHeight)
                        .frame(width: cardWidth, height: cardHeight)
                        .shadow(color: .black.opacity(0.3), radius: 3)
                        .position(slotCenter(index))
                        .transition(.identity) //the flying card is already on this spot when it lands
                }

                if table.phase == .pegging || !cards.isEmpty {
                    Text(verbatim: "\(table.count)")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                        .contentTransition(.numericText(value: Double(table.count)))
                        .position(x: geo.size.width / 2, y: badgeSpace / 2 - 1)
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
        .frame(height: badgeSpace + cardHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: pileLabel))
        .accessibilityHint(pileGlows ? Text("Plays the raised card.", comment: "Cribbage VoiceOver hint on the pegging pile when a card is raised to be played") : Text(verbatim: ""))
        .accessibilityAddTraits(pileGlows ? .isButton : [])
        .accessibilityAction { onPileTap() }
    }

    private var pileLabel: String {
        if let last = table.countCards.last {
            return String(localized: "Count \(table.count). Last card: \(CribbageManager.cardName(last)).", comment: "Cribbage VoiceOver label for the pegging pile. %lld is the running count, %@ the most recent card")
        }
        return String(localized: "Count \(table.count).", comment: "Cribbage VoiceOver label for the empty pegging pile. %lld is the running count")
    }

    /// Played cards keep the look of the deck they came from, matching the card that flew in.
    private func backName(forPlayedCard card: Card) -> String? {
        guard let seat = table.playedCards.firstIndex(where: { $0.contains(card) }), seat != game.mySeat else { return nil }
        return game.cardBack(forSeat: seat)
    }

    // MARK: Crib
    private var crib: some View {
        let stackBack = CurrentTheme.existingBackName(game.cardBack(forSeat: table.dealer))

        return VStack(spacing: 4) {
            ZStack {
                if table.crib.isEmpty {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.white.opacity(0.2), lineWidth: 2)
                        .frame(width: cardWidth, height: cardHeight)
                }
                ForEach(0..<min(table.crib.count, 4), id: \.self) { layer in
                    CrossfadingBackImage(name: stackBack)
                        .frame(width: cardWidth, height: cardHeight)
                        .offset(x: CGFloat(-layer) * 2, y: CGFloat(-layer) * 2)
                        .shadow(radius: layer == 0 ? 3 : 1)
                        .transition(.identity)
                }
            }
            .frame(width: cardWidth, height: cardHeight)
            .shadow(color: cribGlows ? .white.opacity(0.85) : .clear, radius: cribGlows ? 12 : 0)
            .reportsCribbageAnchor(height: cardHeight) { onAnchor(.crib, $0) }

            Text(verbatim: game.cribTitle(table.dealer))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(width: max(cardWidth + 16, 80))
        .contentShape(Rectangle())
        .onTapGesture { onCribTap() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: CribbageManager.cardsLabel(game.cribTitle(table.dealer), table.crib.count)))
        .accessibilityAddTraits(cribGlows ? .isButton : [])
        .accessibilityAction { onCribTap() }
    }
}
