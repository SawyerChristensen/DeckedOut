//
//  DeckPreview.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 12/22/26.
//

import SwiftUI

/// A full deck (Tarot, Enchanted) dealt into the theme picker's hand for a look before it's equipped or
/// bought: a joker, which the card back in the middle turns over into, then the ace, and 2 through king,
/// before the hand comes round to the joker again. Fronts only: the picker has just shown the deck's back.
/// One card of each rank, black and red by turns, from a suit that moves on with every preview: four looks
/// at a deck show all of its cards.
struct DeckPreview: Identifiable {
    enum Item {
        /// The joker, by its painted asset, and the deck's joker of the other color, which it turns over into
        /// when it's tapped. Jokers have no drawn face.
        case joker(String, other: String)
        /// A playing card, and the asset it's painted as.
        case card(Card, painted: String)
    }

    /// Where the joker is in `items`: the card in the middle as a preview opens.
    static let openingIndex = 0

    let id = UUID()
    let theme: DeckTheme
    private(set) var items: [Item]
    /// The look the deck's cards are drawn in while they're enlarged.
    let faceStyle: CardFace.Style

    init(of theme: DeckTheme) {
        self.theme = theme
        faceStyle = .of(back: theme.logoCard)

        func painted(_ name: String) -> String { CurrentTheme.themedFrontName(for: name, of: theme.logoCard) }
        let cards = zip(Rank.allCases, PreviewSuits.next(for: theme.logoCard)).map { rank, suit in
            let card = Card(suit: suit, rank: rank)
            return Item.card(card, painted: painted(card.imageName))
        }
        let joker = painted(MenuJoker.next())
        items = [.joker(joker, other: painted(MenuJoker.upcoming))] + cards
    }

    /// Swaps the joker for the one on its other side, which takes a turn like any other joker shown: the
    /// next one, wherever it is, is the color this has just turned away from.
    mutating func turnJokerOver() {
        guard case .joker(let name, let other) = items[Self.openingIndex] else { return }
        _ = MenuJoker.next()
        items[Self.openingIndex] = .joker(other, other: name)
    }

    /// Warms the asset cache for the painted cards, so none is first decoded on the frame it turns into view.
    func preload() {
        let names = items.flatMap { item -> [String] in
            switch item {
            case .joker(let name, let other): [name, other]
            case .card(_, let name): [name]
            }
        }
        Task.detached(priority: .userInitiated) {
            for name in names { _ = UIImage(named: name) }
        }
    }
}

extension DeckPreview.Item {
    /// The card's name for VoiceOver.
    var spokenName: String {
        switch self {
        case .joker: String(localized: "Joker", comment: "Voice Control/VoiceOver name for a Yaniv joker card")
        case .card(let card, _):
            String(format: String(localized: "%@ of %@", comment: "Voice Control card name, e.g. Queen of Hearts"),
                   card.rank.localizedName, card.suit.localizedName)
        }
    }
}

/// The suits a deck's preview deals its ranks in, ace first: `Suit`'s own order, which alternates black and
/// red, over and over. A deck's first preview starts on a suit drawn at random, and each one after it a suit
/// further on, so a rank comes up in all four suits over four previews.
///
/// Counted per deck, since previews of two decks by turns would otherwise only ever start each on two of the
/// suits. Not saved: the next time the extension loads, every deck draws its first suit again.
enum PreviewSuits {
    /// Where in `Suit.allCases` each deck's next preview starts, by its card back.
    private static var nextStart: [String: Int] = [:]

    /// The deck's next run of suits, one per rank, which moves its start on.
    static func next(for deck: String) -> [Suit] {
        let suits = Suit.allCases
        let start = nextStart[deck] ?? suits.indices.randomElement() ?? 0
        nextStart[deck] = (start + 1) % suits.count
        return Rank.allCases.indices.map { suits[(start + $0) % suits.count] }
    }
}

/// The joker the menu shows next, whichever deck it's for: black first, then red, then black again. One
/// sequence for every tap that shows a joker: a full deck's preview, the joker turned over in one, a card
/// back turned over in the theme picker, or the last card leaving the deck as a game is started. Not saved: it's black first again the
/// next time the extension loads.
enum MenuJoker {
    private static var isRedNext = false

    /// The next joker's default asset, without taking its turn.
    static var upcoming: String { isRedNext ? "jokerRed" : "jokerBlack" }

    /// The next joker's default asset, which moves the sequence on.
    static func next() -> String {
        defer { isRedNext.toggle() }
        return upcoming
    }
}

extension DeckTheme {
    /// The painted front a card-back-only theme's card turns over to show when it's tapped in the picker: a
    /// joker of the theme's own (Prism, American Flag, Spiderweb), or failing that an ace of its own, or a default
    /// joker when it has neither. An ace doesn't take a joker's turn.
    func nextPeekFront() -> String {
        func own(_ names: [String]) -> String? {
            guard let fronts else { return nil }
            return names.map { $0 + fronts }.first(where: CurrentTheme.imageExists)
        }
        if own(["jokerBlack", "jokerRed"]) == nil,
           let ace = own(["aceSpades", "aceHearts", "aceClubs", "aceDiamonds"]) {
            return ace
        }
        return CurrentTheme.themedFrontName(for: MenuJoker.next(), of: logoCard)
    }
}
