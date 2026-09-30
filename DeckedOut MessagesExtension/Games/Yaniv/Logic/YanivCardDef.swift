//
//  YanivCardDef.swift
//  DeckedOut
//

import Foundation

/// The Yaniv deck: the standard 52 (reusing the shared `Card`/`Suit`/`Rank`) plus 2 jokers (docs/yaniv/SPEC.md §0).
/// Values: A = 1, 2-10 face, J/Q/K = 10, Joker = 0.
struct YanivCard: Equatable, Identifiable, Codable {
    let id: Int   // 0...51 = Card(suit: id/13, rank: id%13) (the shared Card's own id formula); 52, 53 = the two jokers

    var isJoker: Bool { id >= 52 }
    var card: Card? { isJoker ? nil : Card(suit: Suit(rawValue: id / 13)!, rank: Rank(rawValue: id % 13)!) }
    var pointValue: Int { isJoker ? 0 : min(card!.rank.rawValue + 1, 10) }
    var imageName: String { isJoker ? (id == 52 ? "jokerRed" : "jokerBlack") : card!.imageName }

    static let canonicalDeck: [YanivCard] = (0..<54).map(YanivCard.init(id:))

    init(id: Int) { self.id = id }

    // Compact Codable, like `Card`'s own scheme.
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.id = try container.decode(Int.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }
}
