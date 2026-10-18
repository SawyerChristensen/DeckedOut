//
//  IdiotEngine.swift
//  DeckedOut
//

import Foundation

/// The rules a table plays by. Picked from the creator's region when the game is created and stored in the table, so
/// every seat plays the same game whatever its own region (as `Crazy8sVariant` does for Crazy 8s).
enum IdiotVariant: String, Codable {
    case idiot    // Shithead / Palace: the face-down cards are played blind once everything else is gone
    case vandtia  // Swedish Vändtia (Pagat, after Dan Glimne): each face-down card turns face up as soon as the face-up
                  // card on it is played, so nothing is played blind; and you may pick up the pile instead of playing

    /// Each face-down card lies under a face-up card and turns face up when that card is played (Vändtia), rather than
    /// being played blind at the end.
    var turnsUpCoveredCards: Bool { self == .vandtia }

    /// A seat may take the pile even when it has a legal play ("if you cannot or do not want to play").
    var allowsChoosingToPickUp: Bool { self == .vandtia }

    /// The variant a newly created game uses, from the creator's region: Sweden, and Swedish-speaking Åland, play
    /// Vändtia; everyone else plays Idiot.
    static func forCurrentRegion() -> IdiotVariant {
        guard let region = Locale.current.region?.identifier else { return .idiot }
        let vandtiaRegions: Set<String> = ["SE", "AX"]
        return vandtiaRegions.contains(region) ? .vandtia : .idiot
    }
}

/// Which of a seat's three groups of cards it may currently play from.
enum IdiotZone: String, Codable { case hand, faceUp, faceDown }

/// A choice a player makes. Everything else in Idiot — drawing, resets, burns, going out, the end of the game — is automatic.
enum IdiotDecision: Codable, Equatable {
    case swap(hand: Card, up: Card)   // swap phase: exchange one hand card with one face-up card
    case ready                        // swap phase: done swapping
    case play([Card])                 // 1-4 cards of one rank, all from the zone the seat may play from
    case playBlind(index: Int)        // 0-2, index into `faceDown` (slots keep their position)
    case pickUp
}

enum IdiotRuleError: Error, Equatable {
    case wrongPhase, notYourTurn, illegalSwap, illegalPlay, illegalPickUp
}

enum IdiotBurnReason: String, Codable { case ten, fourOfAKind }

/// One visible thing that happened, in order. Everything is already applied in the step's `after` table.
enum IdiotEvent: Equatable {
    case swapped(seat: Int, hand: Card, up: Card)
    case ready(seat: Int)
    case playBegan(startSeat: Int)                                      // swap phase over; first seat named
    case played(seat: Int, cards: [Card], zone: IdiotZone)              // hand and face-up plays (a blind card gets `blindFlipped`)
    case blindFlipped(seat: Int, index: Int, card: Card, legal: Bool)   // `after` already has the card on the pile
    case turnedUp(seat: Int, index: Int, card: Card)                    // Vändtia: the card on face-down slot `index` was played, so it's face up now (`after` has it in `faceUp`)
    case drew(seat: Int, count: Int)                                    // stock -> hand, 1...3 cards
    case reset(seat: Int)                                               // a 2 was played
    case burned(seat: Int, reason: IdiotBurnReason)                     // the pile left the game
    case pickedUp(seat: Int, count: Int)                                // pile -> hand (count includes a flipped blind card)
    case finished(seat: Int, place: Int)                                // place 1 = first out
    case gameOver(idiot: Int)
}

struct IdiotStep: Equatable {
    let event: IdiotEvent
    let after: IdiotTable
}

/// Low to high: 3 4 5 6 7 8 9 J Q K A. Ace is high in Idiot (unlike `Rank.rawValue`, which treats Ace as low for
/// Cribbage), so never compare `Rank.rawValue` for strength. 2 and 10 are special and are never compared; they
/// return their own numbers only so the function is total.
func idiotStrength(_ rank: Rank) -> Int { rank == .ace ? 14 : rank.rawValue + 1 }

/// The whole game as plain data: seat-indexed, deterministic, and free of UI.
///
/// The one shuffle comes from `seed`, so any device can re-simulate a turn from the table it started on plus the
/// decisions that were made. 2 to 5 seats, everyone for themselves. Burned cards are deliberately not stored.
///
/// Any field added to this type later must be Optional so older payloads still decode.
struct IdiotTable: Codable, Equatable {
    enum Phase: String, Codable { case swapping, playing, gameOver }

    let seed: UInt64
    let playerCount: Int          // 2...5
    var phase: Phase
    var hands: [[Card]]           // per seat, 3 at deal
    var faceUp: [[Card]]          // per seat, 3 at deal (fewer as played)
    var faceDown: [[Card?]]       // per seat, 3 slots at deal; nil = that slot's card was taken (positions stay put)
    var stock: [Card]             // draw from the end
    var pile: [Card]              // last = top
    var ready: [Bool]             // swap phase: seat declared ready
    var currentSeat: Int          // valid while .playing (the seat to act)
    var finishOrder: [Int]        // seats in the order they went out (the Idiot last, once the game is over)
    var idiotSeat: Int?           // set with .gameOver
    var variant: IdiotVariant?    // nil = .idiot; read it through `rules`
    var faceUpSlots: [[Int]]?     // Vändtia only, parallel to `faceUp`: the face-down slot (0-2) each face-up card sits on

    /// The rules this table plays by.
    var rules: IdiotVariant { variant ?? .idiot }

    // MARK: - Setup

    static func newGame(playerCount: Int, seed: UInt64, variant: IdiotVariant = .idiot) -> IdiotTable {
        let count = min(max(playerCount, 2), 5)
        var deck = shuffledDeck(seed: seed)
        var blind: [[Card?]] = Array(repeating: [], count: count)
        var up: [[Card]] = Array(repeating: [], count: count)
        var hands: [[Card]] = Array(repeating: [], count: count)
        // Nine rounds of one card each, starting at seat 1: three for the face-down cards, then face-up, then hand.
        for round in 0..<9 {
            for offset in 1...count {
                let seat = offset % count
                let card = deck.removeLast()
                switch round / 3 {
                case 0: blind[seat].append(card)
                case 1: up[seat].append(card)
                default: hands[seat].append(card)
                }
            }
        }
        return IdiotTable(seed: seed, playerCount: count, phase: .swapping, hands: hands, faceUp: up, faceDown: blind,
                          stock: deck, pile: [], ready: Array(repeating: false, count: count), currentSeat: 0,
                          finishOrder: [], idiotSeat: nil, variant: variant,
                          faceUpSlots: variant.turnsUpCoveredCards ? Array(repeating: [0, 1, 2], count: count) : nil)
    }

    /// A 52-card deck shuffled from `seed` with our own Fisher-Yates, so every app version agrees.
    static func shuffledDeck(seed: UInt64) -> [Card] {
        var deck: [Card] = []
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                deck.append(Card(suit: suit, rank: rank))
            }
        }
        var rng = IdiotSplitMix64(state: seed)
        for i in stride(from: deck.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            deck.swapAt(i, j)
        }
        return deck
    }

    // MARK: - Derived

    /// The seat whose decision the game is waiting on, or nil once the game is over.
    var actor: Int? {
        switch phase {
        case .swapping: return (0..<playerCount).first { !ready[$0] }
        case .playing:  return currentSeat
        case .gameOver: return nil
        }
    }

    static func isSpecial(_ rank: Rank) -> Bool { rank == .two || rank == .ten }

    /// The group `seat` must play from, or nil if it has nothing left.
    func zoneInPlay(forSeat seat: Int) -> IdiotZone? {
        guard hands.indices.contains(seat) else { return nil }
        if !hands[seat].isEmpty { return .hand }
        guard stock.isEmpty else { return nil }
        if !faceUp[seat].isEmpty { return .faceUp }
        if faceDown[seat].contains(where: { $0 != nil }) { return .faceDown }
        return nil
    }

    /// The minimum strength a played rank must reach, or nil when anything goes (empty pile, or a 2 on top).
    var requirement: Int? {
        guard let top = pile.last, top.rank != .two else { return nil }
        return idiotStrength(top.rank)
    }

    func isPlayable(_ rank: Rank) -> Bool {
        if Self.isSpecial(rank) { return true }
        guard let requirement else { return true }
        return idiotStrength(rank) >= requirement
    }

    /// Playable cards in the zone `seat` is playing from. Blind plays aren't chosen by rank, so `.faceDown` is [].
    func legalCards(forSeat seat: Int) -> [Card] {
        switch zoneInPlay(forSeat: seat) {
        case .hand?:   return hands[seat].filter { isPlayable($0.rank) }
        case .faceUp?: return faceUp[seat].filter { isPlayable($0.rank) }
        default:       return []
        }
    }

    func legalPlayRanks(forSeat seat: Int) -> [Rank] {
        var ranks: [Rank] = []
        for card in legalCards(forSeat: seat) where !ranks.contains(card.rank) { ranks.append(card.rank) }
        return ranks
    }

    /// True when the seat plays from hand or face-up and nothing there is playable. A blind seat always has its blind play.
    func mustPickUp(forSeat seat: Int) -> Bool {
        guard let zone = zoneInPlay(forSeat: seat), zone != .faceDown else { return false }
        return legalCards(forSeat: seat).isEmpty
    }

    /// True when the seat may take the pile: whenever it must, and in Vändtia whenever there's a pile to take and the
    /// seat plays from its hand or face-up cards.
    func canPickUp(forSeat seat: Int) -> Bool {
        if mustPickUp(forSeat: seat) { return true }
        guard rules.allowsChoosingToPickUp, !pile.isEmpty, let zone = zoneInPlay(forSeat: seat) else { return false }
        return zone != .faceDown
    }

    func isOut(_ seat: Int) -> Bool {
        hands[seat].isEmpty && faceUp[seat].isEmpty && faceDown[seat].allSatisfy { $0 == nil }
    }

    /// The next seat clockwise that isn't out, skipping `seat` itself; nil if there is none.
    func nextSeat(after seat: Int) -> Int? {
        (1..<playerCount).map { (seat + $0) % playerCount }.first { !isOut($0) }
    }

    /// The seat holding the lowest plain card (3-9, J-A) in hand; ties go to the lower suit (clubs, diamonds,
    /// hearts, spades), then the lower seat. Seat 0 if no hand holds a plain card.
    private var firstPlayer: Int {
        let suitOrder: [Suit: Int] = [.clubs: 0, .diamonds: 1, .hearts: 2, .spades: 3]
        var best: (strength: Int, suit: Int, seat: Int)?
        for seat in 0..<playerCount {
            for card in hands[seat] where !Self.isSpecial(card.rank) {
                let candidate = (idiotStrength(card.rank), suitOrder[card.suit]!, seat)
                if best == nil || candidate < best! { best = candidate }
            }
        }
        return best?.seat ?? 0
    }

    // MARK: - Decisions

    /// Applies `decision` for `seat`, then resolves everything automatic up to the next decision (or the end of
    /// the game). Returns every step in order. Throws, leaving the table unchanged, if the decision isn't legal.
    mutating func apply(_ decision: IdiotDecision, by seat: Int) throws -> [IdiotStep] {
        var next = self
        var steps: [IdiotStep] = []
        switch decision {
        case .swap(let hand, let up): try next.swap(hand: hand, up: up, by: seat, into: &steps)
        case .ready:                  try next.declareReady(by: seat, into: &steps)
        case .play(let cards):        try next.play(cards, by: seat, into: &steps)
        case .playBlind(let index):   try next.playBlind(index: index, by: seat, into: &steps)
        case .pickUp:                 try next.pickUp(by: seat, into: &steps)
        }
        // Who acts next is bookkeeping with no event of its own; fold it into the final snapshot.
        if !steps.isEmpty { steps[steps.count - 1] = IdiotStep(event: steps[steps.count - 1].event, after: next) }
        self = next
        return steps
    }

    /// Re-simulates a turn. Returns nil if any decision is illegal or the result doesn't match `end`
    /// (e.g. the sender ran a different app version) — callers then show `end` without animating.
    static func replay(from start: IdiotTable, decisions: [IdiotDecision], by seat: Int, expecting end: IdiotTable) -> [IdiotStep]? {
        var table = start
        var steps: [IdiotStep] = []
        for decision in decisions {
            guard let more = try? table.apply(decision, by: seat) else { return nil }
            steps.append(contentsOf: more)
        }
        return table == end ? steps : nil
    }

    private mutating func swap(hand: Card, up: Card, by seat: Int, into steps: inout [IdiotStep]) throws {
        guard phase == .swapping else { throw IdiotRuleError.wrongPhase }
        guard actor == seat else { throw IdiotRuleError.notYourTurn }
        guard let handIndex = hands[seat].firstIndex(of: hand), let upIndex = faceUp[seat].firstIndex(of: up) else {
            throw IdiotRuleError.illegalSwap
        }
        hands[seat][handIndex] = up
        faceUp[seat][upIndex] = hand
        emit(.swapped(seat: seat, hand: hand, up: up), into: &steps)
    }

    private mutating func declareReady(by seat: Int, into steps: inout [IdiotStep]) throws {
        guard phase == .swapping else { throw IdiotRuleError.wrongPhase }
        guard actor == seat else { throw IdiotRuleError.notYourTurn }
        ready[seat] = true
        emit(.ready(seat: seat), into: &steps)
        guard actor == nil else { return } //someone else still has to declare
        phase = .playing
        currentSeat = firstPlayer
        emit(.playBegan(startSeat: currentSeat), into: &steps)
    }

    private mutating func play(_ cards: [Card], by seat: Int, into steps: inout [IdiotStep]) throws {
        guard phase == .playing else { throw IdiotRuleError.wrongPhase }
        guard actor == seat else { throw IdiotRuleError.notYourTurn }
        guard let zone = zoneInPlay(forSeat: seat), zone != .faceDown, let rank = cards.first?.rank,
              cards.count <= 4, Set(cards.map(\.id)).count == cards.count,
              cards.allSatisfy({ $0.rank == rank && (zone == .hand ? hands[seat] : faceUp[seat]).contains($0) }),
              isPlayable(rank) else {
            throw IdiotRuleError.illegalPlay
        }

        var uncovered: [Int] = [] //Vändtia: face-down slots whose face-up card was just played
        if zone == .hand {
            hands[seat].removeAll { cards.contains($0) }
        } else {
            for card in cards {
                guard let index = faceUp[seat].firstIndex(of: card) else { continue }
                faceUp[seat].remove(at: index)
                if let slot = faceUpSlots?[seat].remove(at: index), faceDown[seat][slot] != nil { uncovered.append(slot) }
            }
        }
        pile.append(contentsOf: cards)
        emit(.played(seat: seat, cards: cards, zone: zone), into: &steps)

        for slot in uncovered {
            guard let card = faceDown[seat][slot] else { continue }
            faceDown[seat][slot] = nil
            faceUp[seat].append(card)
            faceUpSlots?[seat].append(slot)
            emit(.turnedUp(seat: seat, index: slot, card: card), into: &steps)
        }

        if zone == .hand, !stock.isEmpty {
            let count = min(3 - hands[seat].count, stock.count)
            if count > 0 {
                hands[seat].append(contentsOf: stock.suffix(count))
                stock.removeLast(count)
                emit(.drew(seat: seat, count: count), into: &steps)
            }
        }
        resolvePile(rank: rank, by: seat, into: &steps)
    }

    private mutating func playBlind(index: Int, by seat: Int, into steps: inout [IdiotStep]) throws {
        guard phase == .playing else { throw IdiotRuleError.wrongPhase }
        guard actor == seat else { throw IdiotRuleError.notYourTurn }
        guard zoneInPlay(forSeat: seat) == .faceDown, faceDown[seat].indices.contains(index),
              let card = faceDown[seat][index] else {
            throw IdiotRuleError.illegalPlay
        }

        faceDown[seat][index] = nil
        let legal = isPlayable(card.rank)
        pile.append(card)
        emit(.blindFlipped(seat: seat, index: index, card: card, legal: legal), into: &steps)
        if legal {
            resolvePile(rank: card.rank, by: seat, into: &steps)
        } else {
            takePile(by: seat, into: &steps) //the flipped card is on the pile, so it comes along
        }
    }

    private mutating func pickUp(by seat: Int, into steps: inout [IdiotStep]) throws {
        guard phase == .playing else { throw IdiotRuleError.wrongPhase }
        guard actor == seat else { throw IdiotRuleError.notYourTurn }
        guard canPickUp(forSeat: seat) else { throw IdiotRuleError.illegalPickUp }
        takePile(by: seat, into: &steps)
    }

    private mutating func takePile(by seat: Int, into steps: inout [IdiotStep]) {
        let count = pile.count
        hands[seat].append(contentsOf: pile)
        pile = []
        emit(.pickedUp(seat: seat, count: count), into: &steps)
        currentSeat = nextSeat(after: seat)! //the seat holds cards again, so at least it is still in the game
    }

    /// After a legal card of `rank` reached the pile: reset, burn, going out, the end of the game, then who acts next.
    private mutating func resolvePile(rank: Rank, by seat: Int, into steps: inout [IdiotStep]) {
        if rank == .two { emit(.reset(seat: seat), into: &steps) }
        var burned = false
        if rank == .ten {
            burned = true
            pile = []
            emit(.burned(seat: seat, reason: .ten), into: &steps)
        } else if pile.count >= 4, pile.suffix(4).allSatisfy({ $0.rank == rank }) { //a 2 that completes four 2s burns too
            burned = true
            pile = []
            emit(.burned(seat: seat, reason: .fourOfAKind), into: &steps)
        }

        if isOut(seat) {
            finishOrder.append(seat)
            emit(.finished(seat: seat, place: finishOrder.count), into: &steps)
        }
        let remaining = (0..<playerCount).filter { !isOut($0) }
        if remaining.count == 1 {
            idiotSeat = remaining[0]
            finishOrder.append(remaining[0]) //the Idiot places last, with no event of its own
            phase = .gameOver
            emit(.gameOver(idiot: remaining[0]), into: &steps)
            return
        }
        // A burn lets the same seat go again, unless it just went out.
        currentSeat = burned && !isOut(seat) ? seat : nextSeat(after: seat)!
    }

    private func emit(_ event: IdiotEvent, into steps: inout [IdiotStep]) {
        steps.append(IdiotStep(event: event, after: self))
    }
}

/// Small, fast, well-mixed PRNG (Steele, Lea & Flood). Its output is fixed by the algorithm, unlike the stdlib's
/// generators. Distinctly named because other engines in this module declare their own copies, and Swift's
/// top-level redeclaration check isn't relaxed by `private`/`fileprivate` access.
private struct IdiotSplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
