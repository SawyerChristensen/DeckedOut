//
//  WhotCardDef.swift
//  DeckedOut
//

import Foundation

/// Whot's five shape-suits. Unlike the standard 52-card deck (`Utility/CardDef.swift`), not every suit carries
/// every number — see `WhotCard.canonicalDeck`.
enum WhotSuit: Int, CaseIterable, Codable {
    case circle, triangle, cross, square, star

    var stringValue: String {
        switch self {
        case .circle:   return "Circle"
        case .triangle: return "Triangle"
        case .cross:    return "Cross"
        case .square:   return "Square"
        case .star:     return "Star"
        }
    }

    /// No official SF Symbol reads as a Whot "cross" shape, so `xmark` stands in (SPEC §2.1).
    var sfSymbolName: String {
        switch self {
        case .circle:   return "circle.fill"
        case .triangle: return "triangle.fill"
        case .cross:    return "xmark"
        case .square:   return "square.fill"
        case .star:     return "star.fill"
        }
    }

    var localizedName: String {
        switch self {
        case .circle:   return String(localized: "Circle", comment: "Whot card suit: a circle shape")
        case .triangle: return String(localized: "Triangle", comment: "Whot card suit: a triangle shape")
        case .cross:    return String(localized: "Cross", comment: "Whot card suit: a cross shape")
        case .square:   return String(localized: "Square", comment: "Whot card suit: a square shape")
        case .star:     return String(localized: "Star", comment: "Whot card suit: a star shape")
        }
    }
}

/// A card from the 54-card Nigerian Whot deck. `suit == nil` is a wild "Whot" card (shown as "20").
struct WhotCard: Equatable, Identifiable, Codable {
    let suit: WhotSuit?
    let number: Int   // 1,2,3,4,5,7,8,10,11,12,13,14 for suited cards; 20 for a Whot card
    let id: Int        // 0...53, index into `canonicalDeck` — the only thing distinguishing the 5 Whot cards

    var isWhot: Bool { suit == nil }
    var isSpecial: Bool { [1, 2, 5, 8, 14].contains(number) }

    init(suit: WhotSuit?, number: Int, id: Int) {
        self.suit = suit
        self.number = number
        self.id = id
    }

    // Compact Codable: only `id` crosses the wire, same trick as `Card` — a table lookup here since the
    // number range isn't dense per suit, so there's no formula back from id to suit/number.
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawId = try container.decode(Int.self)
        guard WhotCard.canonicalDeck.indices.contains(rawId) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid WhotCard id \(rawId)")
        }
        self = WhotCard.canonicalDeck[rawId]
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }

    /// Fixed 54-card deck in canonical order (SPEC §0): circle 0-11, triangle 12-23, cross 24-32, square 33-41,
    /// star 42-48, whot 49-53. The gaps are real — e.g. there is no Cross 4 or Star 10.
    static let canonicalDeck: [WhotCard] = {
        let numbersBySuit: [WhotSuit: [Int]] = [
            .circle:   [1, 2, 3, 4, 5, 7, 8, 10, 11, 12, 13, 14],
            .triangle: [1, 2, 3, 4, 5, 7, 8, 10, 11, 12, 13, 14],
            .cross:    [1, 2, 3, 5, 7, 10, 11, 13, 14],
            .square:   [1, 2, 3, 5, 7, 10, 11, 13, 14],
            .star:     [1, 2, 3, 4, 5, 7, 8],
        ]
        var deck: [WhotCard] = []
        var nextID = 0
        for suit in WhotSuit.allCases {
            for number in numbersBySuit[suit]! {
                deck.append(WhotCard(suit: suit, number: number, id: nextID))
                nextID += 1
            }
        }
        for _ in 0..<5 {
            deck.append(WhotCard(suit: nil, number: 20, id: nextID))
            nextID += 1
        }
        return deck
    }()
}
