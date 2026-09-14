import Foundation

// MARK: - Fixture parsing ("5S", "10H", "JD", "AC")
func card(_ s: String) -> Card {
    let suit: Suit
    switch s.last! {
    case "S": suit = .spades
    case "H": suit = .hearts
    case "C": suit = .clubs
    case "D": suit = .diamonds
    default: fatalError("bad suit in \(s)")
    }
    let rankStr = String(s.dropLast())
    let rank: Rank
    switch rankStr {
    case "A": rank = .ace
    case "J": rank = .jack
    case "Q": rank = .queen
    case "K": rank = .king
    default:
        guard let n = Int(rankStr), (2...10).contains(n) else { fatalError("bad rank in \(s)") }
        rank = Rank(rawValue: n - 1)!
    }
    return Card(suit: suit, rank: rank)
}
func cards(_ s: String) -> [Card] { s.split(separator: " ").map { card(String($0)) } }

struct Breakdown: Equatable, CustomStringConvertible {
    var fifteen = 0
    var pair = 0
    var run = 0
    var flush = 0
    var nobs = 0
    var heels = 0
    var play15 = 0
    var play31 = 0
    var total: Int { fifteen + pair + run + flush + nobs + heels + play15 + play31 }
    var description: String {
        var p: [String] = []
        if fifteen > 0 { p.append("15s \(fifteen)") }
        if play15 > 0 { p.append("15 \(play15)") }
        if play31 > 0 { p.append("31 \(play31)") }
        if pair > 0 { p.append("pairs \(pair)") }
        if run > 0 { p.append("runs \(run)") }
        if flush > 0 { p.append("flush \(flush)") }
        if nobs > 0 { p.append("nobs \(nobs)") }
        if heels > 0 { p.append("heels \(heels)") }
        return "\(total)" + (p.isEmpty ? "" : " (" + p.joined(separator: ", ") + ")")
    }
}

func breakdown(_ score: CribbageScore) -> Breakdown {
    var b = Breakdown()
    for item in score.items {
        switch item.category {
        case .fifteen: b.fifteen += item.points
        case .pair: b.pair += item.points
        case .run: b.run += item.points
        case .flush: b.flush += item.points
        case .nobs: b.nobs += item.points
        case .heels: b.heels += item.points
        case .fifteenPlay: b.play15 += item.points
        case .thirtyOne: b.play31 += item.points
        }
    }
    return b
}

struct Row { let id, name, input, expected, actual: String; let pass: Bool }
var rows: [Row] = []

func expectHand(_ id: String, _ name: String, hand: String, starter: String, crib: Bool = false,
                fifteen: Int = 0, pair: Int = 0, run: Int = 0, flush: Int = 0, nobs: Int = 0) {
    let h = cards(hand), s = card(starter)
    precondition(h.count == 4 && Set(h.map(\.id) + [s.id]).count == 5, "bad fixture \(id)")
    let exp = Breakdown(fifteen: fifteen, pair: pair, run: run, flush: flush, nobs: nobs)
    let score = CribbageScorer.scoreHand(h, starter: s, isCrib: crib)
    let got = breakdown(score)
    rows.append(Row(id: id, name: name, input: "\(hand) + \(starter)\(crib ? " [crib]" : "")",
                    expected: exp.description, actual: got.description,
                    pass: exp == got && score.total == exp.total))
}

func expectPlay(_ id: String, _ name: String, seq: String,
                play15: Int = 0, play31: Int = 0, pair: Int = 0, run: Int = 0) {
    let q = seq.isEmpty ? [] : cards(seq)
    precondition(Set(q.map(\.id)).count == q.count, "dup card in \(id)")
    precondition(q.reduce(0) { $0 + CribbageScorer.countingValue($1) } <= 31, "over 31 in \(id)")
    let exp = Breakdown(pair: pair, run: run, play15: play15, play31: play31)
    let score = CribbageScorer.scorePlay(sequence: q)
    let got = breakdown(score)
    let count = q.reduce(0) { $0 + CribbageScorer.countingValue($1) }
    rows.append(Row(id: id, name: name, input: "[\(seq)] count=\(count)",
                    expected: exp.description, actual: got.description,
                    pass: exp == got && score.total == exp.total))
}

func expectEq<T: Equatable>(_ id: String, _ name: String, _ input: String, _ expected: T, _ actual: T) {
    rows.append(Row(id: id, name: name, input: input, expected: "\(expected)", actual: "\(actual)", pass: expected == actual))
}

// MARK: - Show (hand / crib)
expectHand("H01", "29 hand", hand: "5S 5H 5C JD", starter: "5D", fifteen: 16, pair: 12, nobs: 1)
expectHand("H02", "28: four 5s + ten", hand: "5S 5H 5C 5D", starter: "10H", fifteen: 16, pair: 12)
expectHand("H03", "28: 5-5-5-J + 5, jack off-suit", hand: "5S 5H 5C JS", starter: "5D", fifteen: 16, pair: 12)
expectHand("H04", "24: 4-4-5-6 + 6", hand: "4S 4H 5C 6D", starter: "6S", fifteen: 8, pair: 4, run: 12)
expectHand("H05", "double run of 3: 3-3-4-5 + A", hand: "3S 3H 4C 5D", starter: "AS", fifteen: 2, pair: 2, run: 6)
expectHand("H06", "double-double run 4-4-5-5 + 6", hand: "4S 4H 5C 5D", starter: "6S", fifteen: 8, pair: 4, run: 12)
expectHand("H07", "double-double run 3-3-4-4 + 5", hand: "3S 3H 4C 4D", starter: "5S", fifteen: 4, pair: 4, run: 12)
expectHand("H08", "triple run 3-3-3-4 + 5", hand: "3S 3H 3C 4D", starter: "5S", fifteen: 6, pair: 6, run: 9)
expectHand("H09", "triple run, no 15s: 9-9-9-10 + J", hand: "9S 9H 9C 10D", starter: "JS", pair: 6, run: 9)
expectHand("H10", "23: 5-5-5-4 + 6", hand: "5S 5H 5C 4D", starter: "6S", fifteen: 8, pair: 6, run: 9)
expectHand("H11", "run of 5 A-2-3-4 + 5", hand: "AS 2H 3C 4D", starter: "5S", fifteen: 2, run: 5)
expectHand("H12", "double run of 4: 4-5-6-7 + 7", hand: "4S 5H 6C 7D", starter: "7S", fifteen: 2, pair: 2, run: 8)
expectHand("H13", "zero hand (all even values)", hand: "2S 4H 6C 8D", starter: "KS")
expectHand("H14", "zero hand, no wrap K-A-2", hand: "KS AH 2C 7D", starter: "9S")
expectHand("H15", "4-card flush in hand, off-suit starter", hand: "2H 4H 6H 8H", starter: "KS", flush: 4)
expectHand("H16", "4-card flush in crib, off-suit starter", hand: "2H 4H 6H 8H", starter: "KS", crib: true)
expectHand("H17", "5-card flush in hand", hand: "2H 4H 6H 8H", starter: "QH", flush: 5)
expectHand("H18", "5-card flush in crib", hand: "2H 4H 6H 8H", starter: "QH", crib: true, flush: 5)
expectHand("H19", "3 in hand + starter same suit is not a flush", hand: "2H 4H 6H 8S", starter: "QH")
expectHand("H20", "nobs in hand", hand: "JC 2H 4S 6D", starter: "8C", nobs: 1)
expectHand("H21", "nobs in crib", hand: "JC 2H 4S 6D", starter: "8C", crib: true, nobs: 1)
expectHand("H22", "jack off starter suit: no nobs", hand: "JC 2H 4S 6D", starter: "8D")
expectHand("H23", "starter jack is heels, not nobs", hand: "2H 4S 6D 8C", starter: "JC")
expectHand("H24", "18: 5-J-Q-K + 5 w/ nobs", hand: "5S JH QC KD", starter: "5H", fifteen: 12, pair: 2, run: 3, nobs: 1)
expectHand("H25", "24: 3-3-3-3 + 9", hand: "3S 3H 3C 3D", starter: "9S", fifteen: 12, pair: 12)
expectHand("H26", "24: 7-7-8-8 + 9", hand: "7S 7H 8C 8D", starter: "9S", fifteen: 8, pair: 4, run: 12)
expectHand("H27", "run 5 + 5-flush + nobs (hand)", hand: "9H 10H JH QH", starter: "KH", run: 5, flush: 5, nobs: 1)
expectHand("H28", "run 5 + 5-flush + nobs (crib)", hand: "9H 10H JH QH", starter: "KH", crib: true, run: 5, flush: 5, nobs: 1)
expectHand("H29", "16: 5-5-J-J + K (10-cards pair by rank only)", hand: "5S 5H JC JD", starter: "KS", fifteen: 12, pair: 4)
expectHand("H30", "Q-K-A no wrap, J-Q-K run", hand: "JS QH KC AD", starter: "4H", fifteen: 6, run: 3)

// Item-level structure (for one-line-at-a-time narration)
do {
    let s = CribbageScorer.scoreHand(cards("5S 5H 5C JD"), starter: card("5D"))
    expectEq("I01", "29 hand: # fifteen items", "5S 5H 5C JD + 5D", 8, s.items.filter { $0.category == .fifteen }.count)
    expectEq("I02", "29 hand: # pair items", "5S 5H 5C JD + 5D", 6, s.items.filter { $0.category == .pair }.count)
    expectEq("I03", "29 hand: # nobs items", "5S 5H 5C JD + 5D", 1, s.items.filter { $0.category == .nobs }.count)
    let d = CribbageScorer.scoreHand(cards("4S 4H 5C 5D"), starter: card("6S"))
    let runs = d.items.filter { $0.category == .run(length: 3) }
    expectEq("I04", "double-double run: 4 run(3) items, 3 cards each", "4S 4H 5C 5D + 6S", [3, 3, 3, 3], runs.map { $0.cards.count })
    let f = CribbageScorer.scoreHand(cards("2H 4H 6H 8H"), starter: card("QH"), isCrib: true)
    expectEq("I05", "5-flush item carries 5 cards", "2H 4H 6H 8H + QH [crib]", 5, f.items.first { $0.category == .flush(length: 5) }?.cards.count ?? -1)
    let p = CribbageScorer.scorePlay(sequence: cards("4S 4H 4C"))
    expectEq("I06", "pegging pair royal: one item w/ 3 cards", "[4S 4H 4C]", [3], p.items.map { $0.cards.count })
}

// Heels + counting values
expectEq("E01", "heels: starter jack", "JC", 2, CribbageScorer.heels(starter: card("JC")).total)
expectEq("E02", "heels: starter queen", "QC", 0, CribbageScorer.heels(starter: card("QC")).total)
expectEq("E03", "heels: starter five", "5D", 0, CribbageScorer.heels(starter: card("5D")).total)
expectEq("E04", "countingValue A,5,9,10,J,Q,K", "AS 5S 9S 10S JS QS KS", [1, 5, 9, 10, 10, 10, 10],
         cards("AS 5S 9S 10S JS QS KS").map(CribbageScorer.countingValue))

// MARK: - The play (pegging)
expectPlay("P01", "5 then 10 = fifteen", seq: "5S 10H", play15: 2)
expectPlay("P02", "5 then J = fifteen", seq: "5S JH", play15: 2)
expectPlay("P03", "pair", seq: "7S 7H", pair: 2)
expectPlay("P04", "pair royal", seq: "4S 4H 4C", pair: 6)
expectPlay("P05", "double pair royal", seq: "2S 2H 2C 2D", pair: 12)
expectPlay("P06", "pair royal making 15", seq: "5S 5H 5C", play15: 2, pair: 6)
expectPlay("P07", "run of 3 out of order 4,6,5 (=15)", seq: "4S 6H 5C", play15: 2, run: 3)
expectPlay("P08", "run of 3 out of order 2,4,3", seq: "2S 4H 3C", run: 3)
expectPlay("P09", "pair after 4: 4,5,5", seq: "4S 5H 5C", pair: 2)
expectPlay("P10", "run broken by pair: 4,5,5,6", seq: "4S 5H 5C 6D")
expectPlay("P11", "run of 3: 2,3,4", seq: "2S 3H 4C", run: 3)
expectPlay("P12", "run extended to 4: 2,3,4,5", seq: "2S 3H 4C 5D", run: 4)
expectPlay("P13", "run extended to 5: 2..6", seq: "2S 3H 4C 5D 6S", run: 5)
expectPlay("P14", "run of 6: 2..6 then A", seq: "2S 3H 4C 5D 6S AH", run: 6)
expectPlay("P15", "run of 7: 3,4,5,6,7,A,2", seq: "3S 4H 5C 6D 7S AH 2C", run: 7)
expectPlay("P16", "run of 4 out of order: 4,3,6,5", seq: "4S 3H 6C 5D", run: 4)
expectPlay("P17", "run from last 3 after repeat: 3,4,5,3 (=15)", seq: "3S 4H 5C 3D", play15: 2, run: 3)
expectPlay("P18", "run from last 3 after repeat: 2,3,2,4", seq: "2S 3H 2C 4D", run: 3)
expectPlay("P19", "31 with pair: 9,8,7,7", seq: "9S 8H 7C 7D", play31: 2, pair: 2)
expectPlay("P20", "31 with pair royal: K,7,7,7", seq: "KS 7H 7C 7D", play31: 2, pair: 6)
expectPlay("P21", "31 with run: K,6,7,8", seq: "KS 6H 7C 8D", play31: 2, run: 3)
expectPlay("P22", "31 with face run: A,10,J,Q", seq: "AS 10H JC QD", play31: 2, run: 3)
expectPlay("P23", "31 with double pair royal: K,Q,7,A,A,A,A", seq: "KS QH 7C AS AH AC AD", play31: 2, pair: 12)
expectPlay("P24", "15 + pair: A,7,7", seq: "AS 7H 7C", play15: 2, pair: 2)
expectPlay("P25", "nothing: K,9", seq: "KS 9H")
expectPlay("P26", "pair does not skip a card: 7,8,7", seq: "7S 8H 7C")
expectPlay("P27", "face run J,Q,K (30)", seq: "JS QH KC", run: 3)
expectPlay("P28", "no wrap: K,A,2", seq: "KS AH 2C")
expectPlay("P29", "run of 3 at tail of longer seq: 9,2,3,4", seq: "9S 2H 3C 4D", run: 3)
expectPlay("P30", "empty sequence", seq: "")
expectPlay("P31", "single card", seq: "5S")
expectPlay("P32", "run then pair: 3,4,5,5", seq: "3S 4H 5C 5D", pair: 2)
expectPlay("P33", "10 and J are not a pair", seq: "10S JH")
expectPlay("P34", "K and K are a pair", seq: "KS KH", pair: 2)
expectPlay("P35", "A,2,3,4,5 = 15 + run of 5", seq: "AS 2H 3C 4D 5S", play15: 2, run: 5)
expectPlay("P36", "bare 31: K,Q,J,A", seq: "KS QH JC AD", play31: 2)
expectPlay("P37", "run 3 then dup then run 4 reformed: 5,6,7,5,4? (6,7,5,4)", seq: "5S 6H 7C 5D 4S", run: 4)

// MARK: - Independent reference implementations
@inline(__always) func refValue(_ rank: Int) -> Int { min(rank + 1, 10) }

func refHand(_ hand: [Card], _ starter: Card, crib: Bool) -> Int {
    var pts = 0
    // fifteens by subset-sum DP (a different algorithm from the scorer's bitmask walk)
    var ways = [Int](repeating: 0, count: 16); ways[0] = 1
    var cnt = [Int](repeating: 0, count: 13)
    for c in hand + [starter] {
        let v = refValue(c.rank.rawValue)
        for s in stride(from: 15, through: v, by: -1) { ways[s] += ways[s - v] }
        cnt[c.rank.rawValue] += 1
    }
    pts += 2 * ways[15]
    for n in cnt { pts += n * (n - 1) }
    var r = 0
    while r < 13 {
        if cnt[r] == 0 { r += 1; continue }
        var len = 0, mult = 1
        while r < 13 && cnt[r] > 0 { len += 1; mult *= cnt[r]; r += 1 }
        if len >= 3 { pts += len * mult }
    }
    let s0 = hand[0].suit
    if hand.allSatisfy({ $0.suit == s0 }) {
        if starter.suit == s0 { pts += 5 } else if !crib { pts += 4 }
    }
    if hand.contains(where: { $0.rank == .jack && $0.suit == starter.suit }) { pts += 1 }
    return pts
}

func refPlay(_ seq: [Card]) -> Int {
    guard let last = seq.last else { return 0 }
    var pts = 0
    let total = seq.reduce(0) { $0 + refValue($1.rank.rawValue) }
    if total == 15 || total == 31 { pts += 2 }
    var k = 0
    for c in seq.reversed() { if c.rank == last.rank { k += 1 } else { break } }
    pts += k * (k - 1)
    var mask: UInt32 = 0, best = 0
    for (i, c) in seq.reversed().enumerated() {
        let bit = UInt32(1) << UInt32(c.rank.rawValue)
        if mask & bit != 0 { break } // any longer suffix contains a duplicate
        mask |= bit
        let len = i + 1
        if len >= 3, (mask >> UInt32(mask.trailingZeroBitCount)) == (UInt32(1) << UInt32(len)) - 1 { best = len }
    }
    return pts + best
}

// MARK: - Report
let failed = rows.filter { !$0.pass }
print("| ID | Case | Input | Expected | Actual | Result |")
print("|---|---|---|---|---|---|")
for r in rows { print("| \(r.id) | \(r.name) | `\(r.input)` | \(r.expected) | \(r.actual) | \(r.pass ? "PASS" : "**FAIL**") |") }
print("\nFixture cases: \(rows.count), passed: \(rows.count - failed.count), failed: \(failed.count)")

let deck52: [Card] = Suit.allCases.flatMap { s in Rank.allCases.map { Card(suit: s, rank: $0) } }

if CommandLine.arguments.contains("--fuzz-play") {
    var rng = SystemRandomNumberGenerator()
    var checked = 0, mism = 0
    var examples: [String] = []
    let start = Date()
    for trial in 0..<1_500_000 {
        var pool: [Card]
        if trial % 2 == 0 {
            pool = deck52.shuffled(using: &rng)
        } else {
            // biased: ranks from a narrow window so pairs/pair royals/long runs are common
            let lo = Int.random(in: 0...9, using: &rng), w = Int.random(in: 3...7, using: &rng)
            pool = deck52.filter { $0.rank.rawValue >= lo && $0.rank.rawValue < lo + w }.shuffled(using: &rng)
        }
        var seq: [Card] = [], total = 0
        for c in pool {
            let v = CribbageScorer.countingValue(c)
            if total + v > 31 { break }
            seq.append(c); total += v
            let got = CribbageScorer.scorePlay(sequence: seq).total, ref = refPlay(seq)
            checked += 1
            if got != ref { mism += 1; if examples.count < 10 { examples.append("\(seq.map(\.imageName)) got \(got) ref \(ref)") } }
        }
    }
    print("\nPLAY FUZZ: checked \(checked) prefixes, mismatches \(mism), \(String(format: "%.1f", Date().timeIntervalSince(start)))s")
    examples.forEach { print("  ", $0) }
}

if CommandLine.arguments.contains("--exhaustive") {
    var dist = [Int](repeating: 0, count: 64), cribDist = [Int](repeating: 0, count: 64)
    var mism = 0, cribMism = 0, n = 0, sum = 0, cribSum = 0
    var examples: [String] = []
    let start = Date()
    for a in 0..<52 { for b in (a + 1)..<52 { for c in (b + 1)..<52 { for d in (c + 1)..<52 {
        let hand = [deck52[a], deck52[b], deck52[c], deck52[d]]
        for s in 0..<52 where s != a && s != b && s != c && s != d {
            let st = deck52[s]
            let got = CribbageScorer.scoreHand(hand, starter: st).total
            let gotCrib = CribbageScorer.scoreHand(hand, starter: st, isCrib: true).total
            let ref = refHand(hand, st, crib: false), refCrib = refHand(hand, st, crib: true)
            n += 1; sum += got; cribSum += gotCrib
            dist[min(got, 63)] += 1; cribDist[min(gotCrib, 63)] += 1
            if got != ref { mism += 1; if examples.count < 10 { examples.append("hand \(hand.map(\.imageName)) + \(st.imageName): got \(got) ref \(ref)") } }
            if gotCrib != refCrib { cribMism += 1; if examples.count < 10 { examples.append("crib \(hand.map(\.imageName)) + \(st.imageName): got \(gotCrib) ref \(refCrib)") } }
        }
    }}}}
    print("\nEXHAUSTIVE SHOW: \(n) hand+starter combos in \(String(format: "%.1f", Date().timeIntervalSince(start)))s")
    print("hand mismatches vs reference: \(mism); crib mismatches vs reference: \(cribMism)")
    examples.forEach { print("  ", $0) }
    print(String(format: "mean hand score %.4f, mean crib-rule score %.4f", Double(sum) / Double(n), Double(cribSum) / Double(n)))
    print("score | hand-rule count | crib-rule count")
    for i in 0..<30 { print("\(i) | \(dist[i]) | \(cribDist[i])") }
    let published: [Int] = [1009008, 99792, 2813796, 505008, 2855676, 697508, 1800268, 751324, 1137236, 361224,
                            388740, 51680, 317340, 19656, 90100, 9168, 58248, 11196, 2708, 0,
                            8068, 2496, 444, 356, 3680, 0, 0, 0, 76, 4]
    let diffs = (0..<30).filter { dist[$0] != published[$0] }
    let overflow = dist[30...].reduce(0, +)
    print("hand-rule distribution vs published table (Wikipedia, Cribbage statistics): " + (diffs.isEmpty && overflow == 0 ? "EXACT MATCH, all 30 buckets" : "DIFFERS at \(diffs), overflow \(overflow)"))
}

exit(failed.isEmpty ? 0 : 1)
