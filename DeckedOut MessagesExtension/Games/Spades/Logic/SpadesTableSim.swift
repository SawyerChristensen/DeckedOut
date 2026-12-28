//
//  SpadesTableSim.swift
//  DeckedOut
//
//  Lets the table testers play a Spades table by itself (debug builds only): see TableSimPlayable.swift.
//  `TableSession` answers everything that is the same for every game; this is what only Spades knows.
//

#if DEBUG
import Foundation

extension SpadesManager: TableSimPlayable {
    /// One tap a player could make, through the functions the views call: picking a bid, changing it, confirming it,
    /// playing a card. Now and then it first makes a tap the game has to refuse (a card that can't go on the trick, a
    /// card while the bid sheet is up or while the last one is still landing, Confirm a second time or with nothing
    /// picked, a card when it is someone else's move) and answers "BUG: ..." if the game took it. A refused tap is not
    /// an action: the real one follows in the same call, and out of turn the answer is still nil.
    func simAutoplay() -> String? {
        var refused: [String] = []
        /// Makes a tap the game must refuse. Nil if it did; otherwise the line the table harness fails the game on.
        func taken(_ what: String, _ tap: () -> Void) -> String? {
            let before = simState
            tap()
            guard simState == before else { return "BUG: \(what), was taken by the game" }
            refused.append(what)
            return nil
        }
        func done(_ action: String) -> String {
            refused.isEmpty ? action : "\(action) (refused on the way: \(refused.joined(separator: "; ")))"
        }

        switch phase {
        case .biddingPhase:
            if SimRandom.chance(1, in: 10), let card = SimRandom.pick(displayedPlayerHand),
               let bug = taken("the \(card.rank) of \(card.suit) tapped while the bid sheet was up", { play(card) }) { return bug }
            if pendingBid == nil, SimRandom.chance(1, in: 10),
               let bug = taken("Confirm with no bid picked", { confirmBid() }) { return bug }
            // A bid takes two taps, and a player may change their mind between them.
            if let bid = pendingBid, !SimRandom.chance(1, in: 6) {
                confirmBid()
                if SimRandom.chance(1, in: 4), let bug = taken("a second Confirm", { confirmBid() }) { return bug }
                return done("confirmed \(simName(bid))")
            }
            let bid = SpadesSimPlayer.bid(for: displayedPlayerHand)
            selectPendingBid(bid)
            return done("picked \(simName(bid))")
        case .playPhase:
            let hand = displayedPlayerHand
            if SimRandom.chance(1, in: 6), let dimmed = SimRandom.pick(hand.filter { !playableCardIDs.contains($0.id) }),
               let bug = taken("the \(dimmed.rank) of \(dimmed.suit), which can't go on this trick", { play(dimmed) }) { return bug }
            let legal = hand.filter { playableCardIDs.contains($0.id) }
            guard let card = SpadesSimPlayer.card(for: displayTable, seat: viewerSeat, legal: legal) else { return nil }
            play(card)
            // A second tap before the first card has landed. When the trick was won with it the lead is this seat's
            // too, so only the manager stands between that tap and a card played unseen.
            if SimRandom.chance(1, in: 4), let next = simCardToTapNext(),
               let bug = taken("the \(next.rank) of \(next.suit) tapped while the last card was still on its way", { play(next) }) { return bug }
            return done("played \(card.rank) of \(card.suit)")
        default:
            // Someone else's move, or steps still being shown: the hand is on screen all the same, and gets tapped.
            if SimRandom.chance(1, in: 6), let card = simCardToTapNext(),
               let bug = taken("the \(card.rank) of \(card.suit) tapped when it wasn't this seat's move (\(phase))", { play(card) }) { return bug }
            return nil
        }
    }

    /// Everything a tap could change.
    private struct SimState: Equatable {
        let table: SpadesTable
        let shown: SpadesTable
        let turn: Int
        let decisions: [SpadesDecision]
        let pendingBid: SpadesBid?
        let queued: [Int]
    }

    private var simState: SimState {
        SimState(table: table, shown: displayTable, turn: turnNumber, decisions: turnDecisions, pendingBid: pendingBid, queued: pendingSteps.map(\.id))
    }

    /// A card in the hand on screen for a tap that should do nothing: one the rules would allow if there is one,
    /// since that is the tap only the manager's own guards refuse.
    private func simCardToTapNext() -> Card? {
        guard let seat = mySeat else { return nil }
        let hand = displayedPlayerHand
        let allowed = Set(table.legalPlays(forSeat: seat).map(\.id))
        return SimRandom.pick(hand.filter { allowed.contains($0.id) }) ?? SimRandom.pick(hand)
    }

    private func simName(_ bid: SpadesBid) -> String {
        switch bid {
        case .nilBid: return "nil"
        case .tricks(let count): return "a bid of \(count)"
        }
    }

    var simResult: String { "winningTeam=\(table.winningTeam.map(String.init) ?? "-") scores=\(table.scores) bags=\(table.bags)" }

    var simSummary: String {
        "spades turn=\(turnNumber) mySeat=\(mySeat.map(String.init) ?? "-") phase=\(phase) table=\(table.phase) hand=\(table.handNumber) tricks=\(table.tricksWon) actor=\(table.actor.map(String.init) ?? "-") scores=\(table.scores) pendingBid=\(pendingBid.map(simName) ?? "-") pendingSteps=\(pendingSteps.count) lobbyFull=\(lobbyIsFull) joining=\(isJoiningPhase)"
    }
}

/// The testers' Spades player. It bids about what its hand should take and plays to make that bid, because four
/// players choosing at random need a hundred hands to reach 500, and a tester plays thousands of whole games.
/// Now and then it does anything the rules allow instead, so the unlikely bids and plays are covered too.
/// It sees only what its seat sees: its hand, the bids, the trick on the table and the tricks taken.
private enum SpadesSimPlayer {
    static func strength(_ card: Card) -> Int { card.rank == .ace ? 14 : card.rank.rawValue + 1 }

    static func bid(for hand: [Card]) -> SpadesBid {
        if SimRandom.chance(1, in: 40) { return SimRandom.pick(SpadesManager.bidOptions) ?? .nilBid }
        var tricks = 1.0
        let spadeCount = hand.filter { $0.suit == .spades }.count
        for suit in Suit.allCases {
            let ranks = Set(hand.filter { $0.suit == suit }.map(\.rank))
            if ranks.contains(.ace) { tricks += 1 }
            if suit == .spades {
                if ranks.contains(.king), ranks.count >= 2 { tricks += 1 }
                if ranks.contains(.queen), ranks.count >= 3 { tricks += 1 }
                tricks += Double(max(0, ranks.count - 4))
            } else {
                if ranks.contains(.king), (2...4).contains(ranks.count) { tricks += 0.5 }
                if ranks.count <= 1, spadeCount >= 3 { tricks += ranks.isEmpty ? 1 : 0.5 }
            }
        }
        let highCards = hand.filter { strength($0) >= 12 || ($0.suit == .spades && strength($0) >= 10) }.count
        if tricks < 2, highCards == 0, SimRandom.chance(2, in: 3) { return .nilBid }
        return .tricks(max(1, min(13, Int(tricks))))
    }

    /// Takes the trick while the team's bid still needs tricks, and stays under it otherwise.
    static func card(for table: SpadesTable, seat: Int, legal: [Card]) -> Card? {
        guard legal.count > 1, !SimRandom.chance(1, in: 20) else { return SimRandom.pick(legal) }
        let partner = (seat + 2) % 4
        func bidCount(_ seat: Int) -> Int {
            if case .tricks(let count)? = table.bids[seat] { return count }
            return 0
        }
        func isSpade(_ card: Card) -> Int { card.suit == .spades ? 1 : 0 }
        let wantsTricks = table.bids[seat] != .nilBid
            && table.tricksWon[seat] + table.tricksWon[partner] < bidCount(seat) + bidCount(partner)
        let lowest = legal.min { (strength($0), isSpade($0)) < (strength($1), isSpade($1)) }
        let cheapest = legal.min { (isSpade($0), strength($0)) < (isSpade($1), strength($1)) }

        guard let led = table.currentTrick[table.trickLeader] else {
            guard wantsTricks else { return lowest }
            return legal.first { strength($0) == 14 } ?? legal.filter { $0.suit != .spades }.max { strength($0) < strength($1) } ?? cheapest
        }
        func beats(_ card: Card, _ other: Card) -> Bool {
            card.suit == other.suit ? strength(card) > strength(other) : card.suit == .spades
        }
        var best = (seat: table.trickLeader, card: led)
        for other in 0..<4 {
            if let card = table.currentTrick[other], beats(card, best.card) { best = (other, card) }
        }
        let winners = legal.filter { ($0.suit == led.suit || $0.suit == .spades) && beats($0, best.card) }
        let isLast = table.currentTrick.compactMap { $0 }.count == 3

        guard wantsTricks else {
            // The highest card that still loses the trick, or the lowest there is.
            let losers = legal.filter { !winners.contains($0) }
            return losers.max { (1 - isSpade($0), strength($0)) < (1 - isSpade($1), strength($1)) } ?? lowest
        }
        if winners.isEmpty || (best.seat == partner && (isLast || strength(best.card) >= 12)) { return cheapest }
        // The cheapest card that takes it when nobody plays after or it is a trump, otherwise the best one.
        return isLast || winners[0].suit != led.suit
            ? winners.min { strength($0) < strength($1) }
            : winners.max { strength($0) < strength($1) }
    }
}
#endif
