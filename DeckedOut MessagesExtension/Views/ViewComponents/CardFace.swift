//
//  CardFace.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 9/23/26.
//

import SwiftUI
#if canImport(PocketPokerKit)
import PocketPokerKit
#endif

/// A playing card's face as the app's table deals it: the rank as big as the corner will hold, its
/// suit under it, and one big suit for the art. Everything a decision needs is in the top left
/// corner, which is the part of a card still showing when it's tucked behind the one in front — so
/// a hand fanned as tightly as the Messages table fans one still reads, and a board card or an
/// opponent's shown hand reads at a fraction of the size a painted face needs.
///
/// Drawn rather than painted, so it's sharp at any size. A deck with fronts of its own brings its
/// look to the same layout (`Style.enchanted`: its hand-drawn lettering and suits; `Style.tarot`:
/// its tarot suits under the classic letters), and a back with an ace of spades of its own brings
/// that (`Style.specialAce`). Playing cards are drawn this way while the cards are enlarged, which
/// every deck starts out as; the switch at the end of a hand's button row shrinks them
/// (`CurrentTheme.drawsFronts`), and shrunk, they're the painted fronts in the catalog. Jokers have no
/// drawn face and are always painted.
///
/// Mirrored from PocketPoker, as are its drawings (`Assets.xcassets/CardFaces`).
struct CardFace: View {
    enum Style: Equatable {
        /// Black spades and clubs, red hearts and diamonds.
        case classic
        /// Classic, with the deck's own ace of spades: its big spade cut out of the deck's back.
        case specialAce(SpecialAce)
        /// The Enchanted deck's: its own hand-drawn letters and corner suits, and one of its
        /// fox-filled suits for the art — the more detailed drawing on aces and courts, and the
        /// ace of spades' own fox.
        case enchanted
        /// The Tarot deck's: the classic letters, over the tarot suits drawn in its back's woodcut
        /// look — Wands for clubs, Cups for hearts, Swords for spades, Pentacles for diamonds — in
        /// the corner and as the art, the more detailed drawing on aces and courts.
        case tarot

        /// The style a card back's deck plays in. Only a deck with a whole set of fronts has a
        /// style of its own; a back with an ace of spades of its own deals classic faces around
        /// that ace, and any other back deals classic faces.
        static func of(back: String) -> Style {
            switch DeckTheme.theme(forLogoCard: back)?.fronts {
            case "Enchanted": .enchanted
            case "Tarot": .tarot
            default: SpecialAce.of(back: back).map { .specialAce($0) } ?? .classic
            }
        }
    }

    /// A deck's own ace of spades, made the way its painted ace was: the deck's back laid behind
    /// the big spade, centred on it, and seen only through it.
    struct SpecialAce: Equatable {
        /// The card back the spade is cut from.
        let back: String
        /// How tall the back lies behind the spade, in the spade's heights.
        let scale: CGFloat
        /// Whether the back lies on its side, a quarter turn anticlockwise. The flag stands on end
        /// on the American Flag back, and flies level on its ace.
        var turned = false

        static func of(back: String) -> SpecialAce? { all.first { $0.back == back } }

        private static let all = [
            SpecialAce(back: "cardBackWeb", scale: 1.9),
            // A little bigger than the painted ace's flag, so the back's border stays outside the
            // spade: its tip and foot land in the top and bottom stripes.
            SpecialAce(back: "cardBackAmerica", scale: 1.19, turned: true),
        ]
    }

    let card: Card
    let width: CGFloat
    var style = Style.classic
    /// The card as it lies turned away from the viewer, the way another seat's hand or a board seen
    /// from across the felt does: the big suit in the top left, and the corner in the bottom right
    /// with its suit over its rank. Only the layout turns — every rank and suit is still drawn the
    /// right way up, so the card reads at a glance. The corner is then the card's right-hand edge,
    /// which is the part still showing in a row where each card lies under the one to its left.
    var upsideDown = false

    private var height: CGFloat { width / 0.7 }
    private var isRed: Bool { card.suit == .hearts || card.suit == .diamonds }

    /// The corner's scale. It grows with the card up to a board card's size and then holds, so a
    /// hand dealt big still shows its whole rank in the strip a tight fan leaves uncovered — until
    /// the card is big enough that holding would leave its rank and suit small beside the big suit,
    /// which an iPad's cards are: from there it grows with the card again, at `bigCornerShare` of
    /// its width. A phone's hand is just past that.
    private var corner: CGFloat { max(min(width, 64), width * Self.bigCornerShare) }
    private static let bigCornerShare: CGFloat = 0.7

    /// The default deck's inks: the red and black its painted fronts were printed in.
    private var ink: Color {
        isRed ? Color(red: 1, green: 85 / 255, blue: 85 / 255) : .black
    }

    private var rankText: String {
        switch card.rank {
        case .ace: "A"
        case .king: "K"
        case .queen: "Q"
        case .jack: "J"
        default: "\(card.rank.rawValue + 1)"
        }
    }

    // The corner. The Enchanted letters are drawings with no line spacing around them, so they start
    // lower, fill their own height and sit closer to the suit, landing where the classic glyphs do.
    private var indexLeading: CGFloat { max(width * 0.03, corner * 0.06) }
    private var indexTop: CGFloat { max(width * 0.015, corner * (style == .enchanted ? 0.12 : 0.04)) }
    private var rankHeight: CGFloat { corner * (style == .enchanted ? 0.4 : 0.58) }
    /// The classic suit tucks up into the rank's line. The Tarot cup is wider across its top than a
    /// heart, so its suit sits a little lower, clear of the Q's tail.
    private var rankToSuit: CGFloat {
        switch style {
        case .enchanted: corner * 0.04
        case .tarot: corner * -0.01
        case .classic, .specialAce: corner * -0.05
        }
    }
    /// The classic suit is drawn a little lower than the corner is measured with, clear of the rank's
    /// foot and the Q's tail: only the suit moves, so the big suit keeps its size. Upside down it moves
    /// up, away from the rank.
    private var smallSuitNudge: CGFloat {
        switch style {
        case .classic, .specialAce: corner * (upsideDown ? -0.03 : 0.03)
        case .enchanted, .tarot: 0
        }
    }
    private var smallSuitSize: CGFloat { corner * 0.25 }
    /// Upside down, the classic rank sits lower in its line than it does from the top of it, so the
    /// corner lifts a little to stand as far off the card's edge as the upright corner does. The
    /// Enchanted letters have no line spacing around them and don't need it.
    private var turnedLift: CGFloat { upsideDown && style != .enchanted ? corner * 0.025 : 0 }
    /// How far the corner reaches: past its widest rank or suit, and to the foot of its suit.
    private var indexTrailing: CGFloat { indexLeading + corner * 0.37 }
    private var indexBottom: CGFloat { indexTop + rankHeight + rankToSuit + smallSuitSize }

    var body: some View {
        let shape = CardOutline()
        ZStack(alignment: upsideDown ? .bottomTrailing : .topLeading) {
            shape.fill(Color.white)
            art
            index
        }
        // A card's drawing is a physical object: its corner is its top left in every language, so it
        // doesn't follow the layout direction of the screen it's dealt onto (the menu's hand-size picker).
        .environment(\.layoutDirection, .leftToRight)
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.black.opacity(0.14), lineWidth: max(0.5, width * 0.01)) }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"),
                                                   card.rank.localizedName, card.suit.localizedName)))
    }

    /// The rank over its suit — or, upside down, the suit over its rank, in the opposite corner.
    private var index: some View {
        VStack(spacing: rankToSuit) {
            if upsideDown { indexSuit }
            rank
            if !upsideDown { indexSuit }
        }
        .padding(upsideDown ? .trailing : .leading, indexLeading)
        .padding(upsideDown ? .bottom : .top, indexTop + turnedLift)
    }

    private var indexSuit: some View {
        smallSuit.frame(width: smallSuitSize, height: smallSuitSize).offset(y: smallSuitNudge)
    }

    @ViewBuilder
    private var rank: some View {
        switch style {
        case .enchanted:
            // One drawing per rank in each of the deck's two colours: blue-to-teal for the black
            // suits, pink-to-orange for the red.
            Image("enchRank\(card.rank.stringValue)\(isRed ? "Red" : "Blue")", bundle: .kit)
                .resizable()
                .scaledToFit()
                .frame(width: corner * 0.44, height: rankHeight)
        case .classic, .specialAce, .tarot:
            Text(verbatim: rankText)
                .font(.system(size: corner * 0.56, weight: .bold).width(card.rank == .ten ? .compressed : .condensed))
                .foregroundStyle(ink)
                .lineLimit(1)
                .fixedSize()
                .frame(width: corner * 0.44, height: rankHeight)
        }
    }

    @ViewBuilder
    private var smallSuit: some View {
        switch style {
        case .enchanted:
            Image("enchIndex\(card.suit.stringValue)", bundle: .kit).resizable().scaledToFit()
        case .tarot:
            Image("tarotIndex\(card.suit.stringValue)", bundle: .kit).resizable().scaledToFit()
        case .classic, .specialAce:
            Image(systemName: card.suit.sfSymbolName).resizable().scaledToFit().foregroundStyle(ink)
        }
    }

    /// The big suit.
    @ViewBuilder
    private var art: some View {
        switch style {
        case .enchanted, .tarot:
            let name = drawnArt(style == .tarot ? "tarot" : "ench", of: card.suit)
            let frame = artFrame(for: UIImage(named: name, in: .kit, with: nil)?.size)
            Image(name, bundle: .kit)
                .resizable()
                .scaledToFit()
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
        case .specialAce(let ace) where card.suit == .spades && card.rank == .ace:
            let frame = classicArtFrame
            specialSpade(ace, size: frame.size)
                .position(x: frame.midX, y: frame.midY)
        case .classic, .specialAce:
            let frame = classicArtFrame
            Image(systemName: card.suit.sfSymbolName)
                .resizable()
                .scaledToFit()
                .foregroundStyle(ink)
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
        }
    }

    /// A special ace's big spade: the deck's back, centred behind the spade and seen only through it.
    private func specialSpade(_ ace: SpecialAce, size: CGSize) -> some View {
        // How tall the back lies: its width, when it lies on its side.
        let side = size.height * ace.scale
        return Image(ace.back, bundle: .kit)
            .resizable()
            .frame(width: ace.turned ? side : side * 0.7, height: ace.turned ? side / 0.7 : side)
            .rotationEffect(.degrees(ace.turned ? -90 : 0))
            .frame(width: size.width, height: size.height)
            .mask { Image(systemName: card.suit.sfSymbolName).resizable().scaledToFit() }
    }

    /// A drawn deck's art (`prefix` names its drawings: `ench` for Enchanted, `tarot` for Tarot):
    /// the medium drawing of the suit on 2 to 10, the large one on aces and courts. The names are
    /// how much detail the drawings have; both are shown the same size.
    private func drawnArt(_ prefix: String, of suit: Suit) -> String {
        switch card.rank {
        case .ace, .jack, .queen, .king: "\(prefix)Large\(suit.stringValue)"
        default: "\(prefix)Medium\(suit.stringValue)"
        }
    }

    /// Where the big suit sits: in the bottom right, across from the corner and set in a little
    /// further from the edges than the corner is, as big as it fits without reaching under the
    /// corner — rising beside it or spreading below it, whichever lets a suit of its shape grow
    /// bigger — and no bigger than most of the card. Upside down, the same spot turned round into
    /// the top left.
    private func artFrame(for art: CGSize?) -> CGRect {
        turnedIfUpsideDown(uprightArtFrame(for: art))
    }

    /// Where the classic big suit sits: in the bottom right, about as big as the Enchanted drawings.
    /// Sized as big as it fits, a solid SF suit is wider than the drawings and spreads across the
    /// card until it no longer reads as sitting in the corner. Every suit is drawn at one scale,
    /// since SF's suits are drawn to look alike at one size: a little bigger than the biggest that
    /// fits each of the four in the room its Enchanted drawing takes — exactly that looks small
    /// beside the drawings — and never too big for any of them to clear the corner.
    private var classicArtFrame: CGRect {
        let fits = Suit.allCases.map { suit in
            let symbol = Self.symbolSize(suit)
            let drawing = uprightArtFrame(for: UIImage(named: drawnArt("ench", of: suit), in: .kit, with: nil)?.size ?? symbol).size
            let room = uprightArtFrame(for: symbol).size
            return (drawing: min(drawing.width / symbol.width, drawing.height / symbol.height),
                    room: min(room.width / symbol.width, room.height / symbol.height))
        }
        let scale = min((fits.map(\.drawing).min() ?? 1) * 1.1, fits.map(\.room).min() ?? 1)
        let art = Self.symbolSize(card.suit)
        let size = CGSize(width: art.width * scale, height: art.height * scale)
        let right = width * (1 - Self.artInset), bottom = height - width * Self.artInset
        return turnedIfUpsideDown(CGRect(x: right - size.width, y: bottom - size.height, width: size.width, height: size.height))
    }

    /// Each suit's SF symbol's size at its default point size — how the four compare.
    private static func symbolSize(_ suit: Suit) -> CGSize {
        UIImage(systemName: suit.sfSymbolName)?.size ?? CGSize(width: 1, height: 1)
    }

    /// How far the big suit is set in from the card's right and bottom edges, in the card's widths.
    private static let artInset: CGFloat = 0.085

    /// An upright frame, turned round into the opposite corner when the card lies upside down.
    private func turnedIfUpsideDown(_ frame: CGRect) -> CGRect {
        guard upsideDown else { return frame }
        return CGRect(x: width - frame.maxX, y: height - frame.maxY, width: frame.width, height: frame.height)
    }

    private func uprightArtFrame(for art: CGSize?) -> CGRect {
        let art = art ?? CGSize(width: 1, height: 1)
        let margin = width * 0.06, inset = width * Self.artInset, gap = corner * 0.05
        let right = width - inset, bottom = height - inset
        let beside = min((right - indexTrailing - gap) / art.width, (bottom - margin) / art.height)
        let below = min((right - margin) / art.width, (bottom - indexBottom - gap) / art.height)
        let scale = min(max(beside, below), width * 0.88 / art.width, height * 0.64 / art.height)
        let size = CGSize(width: art.width * scale, height: art.height * scale)
        return CGRect(x: right - size.width, y: bottom - size.height, width: size.width, height: size.height)
    }
}

/// A drawn face laid out exactly the way a painted front is (`.resizable().aspectRatio(0.7,
/// contentMode: .fit)`): as wide as the room it's given allows, up to its height's worth, and the
/// face drawn to whatever size that comes to. A `CardFace` on its own is a fixed size, so in a tight
/// row it held its width where a painted front gave some up — in the menu's hand-size picker that
/// squeezed the New Game button beside it onto two lines and pushed the menu's top up. Swapping a
/// painted front for this never moves anything around it.
struct FittedCardFace: View {
    let card: Card
    var style = CardFace.Style.classic
    var upsideDown = false

    var body: some View {
        Color.clear
            .aspectRatio(0.7, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    CardFace(card: card, width: proxy.size.width, style: style, upsideDown: upsideDown)
                }
            }
    }
}

/// A card's outline at any size: a continuous rounded rectangle, its corners a tenth of its width.
/// The faces are cut to it, and the backs have it in their art (`scripts/round_card_backs.py`), so
/// anything drawn around a card — a ring, a clip, a highlight — follows the card's own edge.
struct CardOutline: InsettableShape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: max(0, rect.width * 0.1 - inset), style: .continuous)
            .path(in: rect.insetBy(dx: inset, dy: inset))
    }

    func inset(by amount: CGFloat) -> CardOutline { CardOutline(inset: inset + amount) }
}

extension Card {
    /// The card an asset name like `aceClubs` (`imageName`) stands for, or nil for anything else.
    init?(imageName: String) {
        guard let card = Self.byImageName[imageName] else { return nil }
        self = card
    }

    private static let byImageName: [String: Card] = Dictionary(uniqueKeysWithValues:
        Suit.allCases.flatMap { suit in Rank.allCases.map { Card(suit: suit, rank: $0) } }.map { ($0.imageName, $0) })
}
