import Foundation

/// How a fuzzed seat chooses among its legal cards. Random play alone rarely strings the attack cards together,
/// and those are what once kept a game from ever ending.
enum FuzzStyle: String, CaseIterable {
    case random      // any legal card
    case attacker    // Pick Two, Pick Three and General Market whenever one is legal, then 8s and Hold Ons
    case hoarder     // plain cards first, keeping the attack cards and Whots for last
    case shedder     // the heaviest legal card, as someone playing for the count would

    func pick(from legal: [WhotCard], rng: inout HarnessRNG) -> WhotCard {
        switch self {
        case .random:
            return legal[Int(rng.next() % UInt64(legal.count))]
        case .attacker:
            let order = [2, 5, 14, 8, 1]
            return legal.min { (order.firstIndex(of: $0.number) ?? order.count, $0.id) < (order.firstIndex(of: $1.number) ?? order.count, $1.id) }!
        case .hoarder:
            func rank(_ card: WhotCard) -> Int { card.isWhot ? 2 : (card.isSpecial ? 1 : 0) }
            return legal.min { (rank($0), $0.id) < (rank($1), $1.id) }!
        case .shedder:
            return legal.max { (WhotTable.countValue(of: $0), $0.id) < (WhotTable.countValue(of: $1), $1.id) }!
        }
    }
}

/// What the fuzzed games did, so a rule that never came up shows as a failure rather than as a pass.
struct FuzzCoverage {
    var games = 0, decisions = 0, longest = 0
    var wentOut = 0, onCount = 0, reshuffled = 0
    var events: [String: Int] = [:]
    var shapelessLastWhot = 0, splitPenalties = 0, splitGeneralMarkets = 0, heldTurns = 0
}

/// The most decisions a game can take: each is a card played or a draw, a card is played only if it was dealt or
/// drawn, and the market gives out what it started with plus one pile of played cards per turn-over.
func decisionBound(playerCount: Int) -> Int {
    let dealt = 6 * playerCount
    let drawable = (54 - dealt) + WhotTable.marketRefills * 53
    return dealt + 2 * drawable
}

/// Fuzzes `gamesPerCount` games at each player count 2-5 in each style, checking invariants (SPEC §2.5) after every
/// step, that the game ends within `decisionBound`, determinism, JSON round-trip equality, and replay equality for
/// every decision and every whole turn.
func runFuzz(gamesPerCount: Int) {
    var coverage = FuzzCoverage()
    for playerCount in 2...5 {
        for (index, style) in FuzzStyle.allCases.enumerated() {
            for game in 0..<gamesPerCount {
                let seed = UInt64(playerCount) &* 1_000_003 &+ UInt64(index) &* 7_919 &+ UInt64(game)
                runOneFuzzGame(playerCount: playerCount, seed: seed, style: style, coverage: &coverage)
            }
        }
    }
    print("fuzz: \(coverage.games) games, \(coverage.decisions) decisions (longest game \(coverage.longest)); \(coverage.wentOut) won by going out, \(coverage.onCount) on the count, \(coverage.reshuffled) turned the market over")
    print("fuzz: events \(coverage.events.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
    print("fuzz: \(coverage.heldTurns) turns of more than one decision, \(coverage.splitPenalties) penalties drawn across a turn-over, \(coverage.splitGeneralMarkets) General Markets across one, \(coverage.shapelessLastWhot) Whots played last with no shape")

    for kind in ["played", "skipped", "generalMarketDrawn", "drew", "marketReshuffled", "marketRanOut", "gameOver"] {
        check(coverage.events[kind, default: 0] > 0, "fuzz coverage: no \(kind) event in \(coverage.games) games")
    }
    check(coverage.wentOut > 0 && coverage.onCount > 0, "fuzz coverage: both endings should come up (\(coverage.wentOut) went out, \(coverage.onCount) on the count)")
    if gamesPerCount >= 200 {
        check(coverage.splitPenalties > 0, "fuzz coverage: no penalty was drawn across a turn-over")
        check(coverage.splitGeneralMarkets > 0, "fuzz coverage: no General Market crossed a turn-over")
        check(coverage.shapelessLastWhot > 0, "fuzz coverage: no Whot was played last without a shape")
        check(coverage.heldTurns > 0, "fuzz coverage: no turn held more than one decision")
    }
}

private func runOneFuzzGame(playerCount: Int, seed: UInt64, style: FuzzStyle, coverage: inout FuzzCoverage) {
    let context = "fuzz p\(playerCount) \(style.rawValue) seed \(seed)"
    var rng = HarnessRNG(state: seed ^ 0xD1B5_4A32_D192_ED03)
    var table = WhotTable.newGame(playerCount: playerCount, seed: seed)
    checkInvariants(table, "\(context): initial deal", final: true)
    check(table.currentSeat == 1 % playerCount && table.hands.allSatisfy { $0.count == 6 }, "\(context): the deal")

    let maxDecisions = decisionBound(playerCount: playerCount)
    var decisionCount = 0
    var didReshuffle = false
    var turnStart = table, turnDecisions: [WhotDecision] = [], turnEvents: [WhotEvent] = []
    while table.phase == .playing, decisionCount <= maxDecisions {
        decisionCount += 1
        guard let seat = table.actor else { break }
        let before = table

        let decision: WhotDecision
        let legal = table.legalPlays(forSeat: seat)
        if legal.isEmpty {
            check(table.mustDraw(forSeat: seat), "\(context): no legal plays but mustDraw is false")
            decision = .draw
        } else {
            check(!table.mustDraw(forSeat: seat), "\(context): a legal play and mustDraw at once")
            let card = style.pick(from: legal, rng: &rng)
            // A Whot played last needs no shape; half the time one is named anyway, as an older sender would.
            let isLast = table.hands[seat].count == 1
            let named = WhotSuit.allCases[Int(rng.next() % UInt64(WhotSuit.allCases.count))]
            let calledSuit: WhotSuit? = card.isWhot && !(isLast && rng.next() % 2 == 0) ? named : nil
            if card.isWhot, calledSuit == nil { coverage.shapelessLastWhot += 1 }
            decision = .play(card: card, calledSuit: calledSuit)
        }

        // Every legal decision must succeed.
        let steps = apply(&table, decision, by: seat, "\(context) decision \(decisionCount)")
        check(!steps.isEmpty, "\(context): a legal decision produced no steps")
        check(steps.last?.after == table, "\(context) decision \(decisionCount): the last step isn't the table the decision left")
        for (index, step) in steps.enumerated() {
            checkInvariants(step.after, "\(context) decision \(decisionCount) step \(describe(step.event))", final: index == steps.count - 1)
            coverage.events[kind(step.event), default: 0] += 1
            checkStep(step, before: index == 0 ? before : steps[index - 1].after, "\(context) decision \(decisionCount) step \(describe(step.event))")
        }
        let kinds = steps.map { kind($0.event) }
        if kinds.contains("marketReshuffled") {
            didReshuffle = true
            if kinds.first == "drew" { coverage.splitPenalties += 1 }
            if kinds.filter({ $0 == "generalMarketDrawn" }).count > 1 { coverage.splitGeneralMarkets += 1 }
        }
        // A seat only ever gains cards on its own draw or someone's General Market, and only loses the one it plays.
        let delta = (0..<playerCount).map { table.hands[$0].count - before.hands[$0].count }
        switch decision {
        case .play(let card, _):
            check(delta[seat] == -1, "\(context): playing changed the player's hand by \(delta[seat])")
            let others = (0..<playerCount).filter { $0 != seat }.map { delta[$0] }
            check(others.allSatisfy { $0 == 0 || ($0 == 1 && card.number == 14) }, "\(context): a play changed other hands by \(others)")
        case .draw:
            check(delta[seat] >= 0 && delta[seat] <= before.drawAmount && (0..<playerCount).allSatisfy { $0 == seat || delta[$0] == 0 },
                  "\(context): a draw changed hands by \(delta)")
            // Short only when the market gave out: then the game is over.
            check(delta[seat] == before.drawAmount || table.endedOnCount, "\(context): drew \(delta[seat]) of \(before.drawAmount) owed and the game went on")
        }

        // Determinism: replaying the same decision from the same starting table reaches the same result.
        var replayOne = before
        let replaySteps = try? replayOne.apply(decision, by: seat)
        check(replayOne == table, "\(context): re-applying the same decision from the same table diverged")
        check(replaySteps?.map { $0.event } == steps.map { $0.event }, "\(context): re-applying the same decision produced different events")

        // JSON round trip.
        if let data = try? JSONEncoder().encode(table), let decoded = try? JSONDecoder().decode(WhotTable.self, from: data) {
            check(decoded == table, "\(context): JSON round trip changed the table")
        } else {
            check(false, "\(context): JSON encode/decode failed")
        }

        // A whole turn (every decision until the turn passes to another seat) replays from the table it began on,
        // as the receiving devices do.
        turnDecisions.append(decision)
        turnEvents.append(contentsOf: steps.map { $0.event })
        if table.actor != seat {
            if let replayed = WhotTable.replay(from: turnStart, decisions: turnDecisions, by: seat, expecting: table) {
                check(replayed.map { $0.event } == turnEvents, "\(context): WhotTable.replay events differ from the real turn's")
            } else {
                check(false, "\(context): WhotTable.replay failed to reproduce a real turn of \(turnDecisions.count) decisions")
            }
            if turnDecisions.count > 1 { coverage.heldTurns += 1 }
            turnStart = table
            turnDecisions = []
            turnEvents = []
        }
    }

    check(table.phase == .gameOver, "\(context): the game didn't end within \(maxDecisions) decisions")
    checkInvariants(table, "\(context): final", final: true)
    coverage.games += 1
    coverage.decisions += decisionCount
    coverage.longest = max(coverage.longest, decisionCount)
    if table.endedOnCount { coverage.onCount += 1 } else if table.phase == .gameOver { coverage.wentOut += 1 }
    if didReshuffle { coverage.reshuffled += 1 }
}

/// A step's event says what really happened between the table before it and the one after.
private func checkStep(_ step: WhotStep, before: WhotTable, _ context: String) {
    let after = step.after
    let delta = (0..<after.playerCount).map { after.hands[$0].count - before.hands[$0].count }
    switch step.event {
    case .dealt:
        check(false, "\(context): a decision dealt")
    case .played(let seat, let card, _):
        check(after.topCard == card && delta[seat] == -1, "\(context): the card isn't on the pile")
    case .skipped(let seats):
        check(!seats.isEmpty && !seats.contains(before.currentSeat) && Set(seats).count == seats.count, "\(context): skipped \(seats) on seat \(before.currentSeat)'s turn")
        check(delta.allSatisfy { $0 == 0 }, "\(context): a skip moved cards")
    case .generalMarketDrawn(let seats):
        check(!seats.isEmpty, "\(context): General Market for nobody")
        check((0..<after.playerCount).allSatisfy { delta[$0] == (seats.contains($0) ? 1 : 0) }, "\(context): seats \(seats) named, hands changed by \(delta)")
        check(before.stock.count - after.stock.count == seats.count, "\(context): the market gave \(before.stock.count - after.stock.count) cards to \(seats.count) seats")
    case .drew(let seat, let count):
        check(count > 0 && delta[seat] == count && before.stock.count - after.stock.count == count, "\(context): hand grew by \(delta[seat]), market shrank by \(before.stock.count - after.stock.count)")
    case .marketReshuffled:
        check(before.stock.isEmpty && after.discard.count == 1 && after.stock.count == before.discard.count - 1 && after.topCard == before.topCard,
              "\(context): the turn-over didn't move everything under the top card")
        check(after.marketRefillsLeft == before.marketRefillsLeft - 1 && delta.allSatisfy { $0 == 0 }, "\(context): the turn-over wasn't counted")
    case .marketRanOut:
        check(after.stock.isEmpty && after.pendingPenalty == nil && delta.allSatisfy { $0 == 0 }, "\(context): the market ran out with cards in it")
    case .gameOver(let winningSeat):
        check(after.phase == .gameOver && after.winningSeat == winningSeat, "\(context): the winner isn't on the table")
    }
}
