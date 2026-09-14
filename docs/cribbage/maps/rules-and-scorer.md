# Cribbage rules spec and CribbageScorer verification

## 0. Verdict
- **No scorer bugs found.** `CribbageScorer` agreed with the expected result on all 77 hand-worked cases, checking both the total and the points per category. It also matched an independent reference implementation on every possible hand plus starter (12,994,800 combinations, under both hand and crib rules) and on 6.9M random pegging sequences.
- **One false alarm, now fixed.** On the first run, case H30 used starter 4♠ with J♠ in the hand. That really is nobs, so the scorer was right and my expected value was wrong. I changed the starter to 4♥.
- **Two rules problems in the untracked `CribbageGameManager.swift`** (section 4). Neither is in the scorer.

Files: `docs/cribbage/tools/scorer-harness/main.swift` (the harness), `fixtures.md` (full table) and `run.log` (fuzz and exhaustive output), all in the same folder. Build: `swiftc -O CardDef.swift CribbageScorer.swift main.swift -o harness`. Run with `./harness`, `./harness --fuzz-play` or `./harness --exhaustive`.

---

## 1. Rules spec for implementation (2, 3 and 4 players)

Terms: "left of X" means the next seat clockwise, i.e. `(seat + 1) % n` in a seat-indexed V2 state. Pone is the 2-player non-dealer. Card values come from `CribbageScorer.countingValue` (A=1, 2–10 face value, J/Q/K=10). Rank order is ace low to king high by `Rank.rawValue`, with no wrap (K-A-2 is not a run).

### 1. Players, target, first dealer
1.1. Supported sizes: 2 players, 3 players (each for themselves), and 4 players as two fixed teams sitting opposite each other (seats 0+2 vs 1+3). Individual 4-player and 5-player variants exist; don't support them. The game goes to **121** (ACC 1.1). You don't need to land on exactly 121.
1.2. First dealer, traditionally: everyone cuts and the lowest card deals (ace low). Equal ranks mean reshuffle and cut again (ACC 3.2). In the app, the creator dealing (current manager, line 102) or a random seat is acceptable. For later games in the same thread, rotate who deals first; Pagat says the other player deals first in game 2.
1.3. After every hand, once the crib has been scored, the deal passes one seat to the left. With 2 players it alternates.

### 2. Deal and discard
| Players | Cards each | Extra card to crib from deck | Each discards | Kept hand | Crib | Stock left |
|---|---|---|---|---|---|---|
| 2 | 6 | 0 | 2 | 4 | 4 | 40 |
| 3 | 5 | 1 | 1 | 4 | 4 | 36 |
| 4 | 5 | 0 | 1 | 4 | 4 | 32 |

2.1. Deal one card at a time, starting left of the dealer, with the dealer receiving last (ACC 1.5.b; the manager's lines 88–91 already do this). In 3-player, one card from the deck goes face down into the crib.
2.2. Everyone discards at the same time; there is no turn order. The crib belongs to the dealer (in 4-player, the dealer's team). Discards can't be taken back once everyone has discarded (ACC 5.3.a).
2.3. Before the cut, every kept hand must have 4 cards and the crib must have exactly 4.

### 3. Starter and his heels
3.1. **Only after all discards are in**, turn a random card from the stock face up as the starter (ACC 6.1.a). It isn't played; it only counts in the show.
3.2. If the starter is a Jack, the dealer (or dealer's team) immediately scores 2, before any card is played (`CribbageScorer.heels(starter:)`). This counts toward 121 and **can win the game on the spot** (ACC 6.3.b), in which case nothing is played or counted.

### 4. The play (pegging)
4.1. The player left of the dealer (the pone in 2-player) plays first (ACC 7.1.b). Turns go clockwise. Each card adds to a running count.
4.2. A card is legal if `count + countingValue(card) <= 31`. **If a player has any legal card, they must play one** (holding one back is a renege, ACC 7.3), but they may choose which. The UI should disable illegal cards.
4.3. A player with no legal card, including a player with no cards left, is **"go" for this count**. The count only rises, so a player who is go stays go until the reset; skip them. Being go doesn't take a player out of the hand: they still play their cards in later counts.
4.4. **Points for each card played**: `CribbageScorer.scorePlay(sequence: cardsSinceReset)`.
- A count of exactly 15 scores 2; exactly 31 scores 2.
- Pairs are counted from the end of the sequence backwards, same rank only (10 and J are not a pair): pair 2, three of a kind 6, four of a kind 12. Any card in between breaks it (7-8-7 scores nothing).
- A run is the longest set of ≥3 cards at the end of the sequence whose ranks are all different and consecutive, **in any order** (4-6-5 counts; 4-3-6-5 is a run of 4). Scores its length, 3 up to 7 (A–7 adds up to 28). A repeated rank inside that end group kills the run (4-5-5-6 scores 0 for runs). The last three cards can still form a run after a repeat earlier (2-3-2-4 scores 3).
- Points stack: 15 or 31 **plus** a pair, or 15 or 31 **plus** a run. One card can't score both a pair and a run.
4.5. **Go.** Once *nobody* can play, including the player who just played, the player who laid the last card scores **1**. If the count is exactly 31 they already have 2 and get **no extra go point**; the ACC scoring chart allows only one of those per card.
- 2-player: after the opponent is go, the other player keeps playing legal cards one after another, scoring each, then takes the go point.
- 3 and 4 players: go players are skipped and the rest continue in turn. A player who hasn't said go gets another turn even after others have played. When every player is go, the last one to play scores 1 (Pagat, Wikipedia).
4.6. **Reset.** After a go point or a 31, the count goes back to 0 and the sequence is cleared. **Pairs and runs never carry over a reset.** A go **by itself is not a reset**: combinations formed while someone was go still count (Pagat). Only pass the since-reset cards to `scorePlay`.
4.7. **Who starts the next count:** the player left of whoever played the last card. If that player has no cards, move left to the next player who does. In 2-player this is the same as ACC 1.5.e(2) (the player who said go starts). If only one player has cards left, they keep starting counts alone.
4.8. **Last card:** the final card of the whole play scores 1, or 2 in total if it makes 31. It's just the go rule applied to the final count.
4.9. **The game ends the moment any score reaches ≥121** during the play (a combo or a go). Stop playing and skip the show.
4.10. In 4-player, every point goes to the scoring player's team total.
4.11. The go check is local work: V1 state already carries both hands (`senderHand`, `receiverHand`), so the sending device can detect a go and let a player play several cards in a row without a round trip.

### 5. The show
5.1. Order: start left of the dealer and go clockwise, dealer's hand last, then the crib (scored by the dealer).
- 2-player: pone, dealer, crib (ACC 9.2).
- 3-player: left, right, dealer, crib.
- 4-player: left (opponents), across (dealer's partner), right (opponents), dealer, crib.
5.2. **Score one step at a time and check for a win after each** (ACC 9.2: each step finishes before the next starts). The pone can reach 121 before the dealer ever counts. Don't add everything up and then compare.
5.3. Hands use `scoreHand(hand, starter:)`; the crib uses `scoreHand(crib, starter:, isCrib: true)`.
- Every separate combination of cards adding to 15 scores 2.
- Every pair scores 2 (three of a kind 6, four of a kind 12).
- Runs: every distinct run of the longest possible length scores its length; shorter runs inside it don't count. Examples: double run of 3 is 6+2, double-double is 12+4, triple is 9+6.
- **Flush in a hand**: all 4 hand cards the same suit is 4, or 5 if the starter matches too. **Flush in the crib**: only 5, when all 5 cards share a suit. A 4-card crib flush scores 0.
- **Nobs**: the Jack of the starter's suit in a hand or crib scores 1. A Jack *starter* is not nobs; it was already scored as heels.
5.4. In 4-player, each hand is counted at its own seat in the order above, not grouped with the partner's.

### 6. End of game, skunks, muggins
6.1. The first player or team to reach 121 wins. The manager's `addPoints` already caps scores at 121 (lines 173–181).
6.2. **Skunk.** ACC: winning by 31 or more, i.e. the loser has ≤90 (hole 90 is the "stink hole"). Common house rules: double skunk when the loser has ≤60, triple when ≤30 (Wikipedia; Pagat's "lurch" is ≤60). Apps usually show skunks as a label or in stats only. **Recommendation:** a cosmetic label worked out from the final scores (`121 - loser >= 31` is a skunk, `>= 61` a double skunk). Don't store it in game state.
6.3. **Muggins** (claiming points the opponent missed counting) is the ACC's only optional rule (10.1.a). **Don't implement it**, because the app counts automatically.

---

## 2. Harness results

**Result: 77 of 77 PASS.** For every row the actual result equalled the expected one, both total and per category. Cards are written rank then suit: S spades, H hearts, C clubs, D diamonds.

### Show (hand and crib)
| ID | Case | Input | Expected = Actual | Result |
|---|---|---|---|---|
| H01 | 29 hand | 5S 5H 5C JD + 5D | 29 (15s 16, pairs 12, nobs 1) | PASS |
| H02 | four 5s + ten | 5S 5H 5C 5D + 10H | 28 (15s 16, pairs 12) | PASS |
| H03 | 5-5-5-J + 5, off-suit J | 5S 5H 5C JS + 5D | 28 | PASS |
| H04 | 4-4-5-6 + 6 | 4S 4H 5C 6D + 6S | 24 (15s 8, pairs 4, runs 12) | PASS |
| H05 | double run 3-3-4-5 + A | 3S 3H 4C 5D + AS | 10 (15s 2, pairs 2, runs 6) | PASS |
| H06 | double-double 4-4-5-5 + 6 | 4S 4H 5C 5D + 6S | 24 (15s 8, pairs 4, runs 12) | PASS |
| H07 | double-double 3-3-4-4 + 5 | 3S 3H 4C 4D + 5S | 20 (15s 4, pairs 4, runs 12) | PASS |
| H08 | triple run 3-3-3-4 + 5 | 3S 3H 3C 4D + 5S | **21** (15s 6, pairs 6, runs 9) | PASS |
| H09 | triple run, no 15s | 9S 9H 9C 10D + JS | 15 (pairs 6, runs 9) | PASS |
| H10 | 5-5-5-4 + 6 | 5S 5H 5C 4D + 6S | 23 (15s 8, pairs 6, runs 9) | PASS |
| H11 | run of 5 | AS 2H 3C 4D + 5S | 7 (15s 2, runs 5) | PASS |
| H12 | double run of 4 | 4S 5H 6C 7D + 7S | 12 (15s 2, pairs 2, runs 8) | PASS |
| H13 | zero hand (all even) | 2S 4H 6C 8D + KS | 0 | PASS |
| H14 | zero, K-A-2 no wrap | KS AH 2C 7D + 9S | 0 | PASS |
| H15 | 4-flush in hand, off-suit starter | 2H 4H 6H 8H + KS | 4 | PASS |
| H16 | same, crib | 2H 4H 6H 8H + KS [crib] | 0 | PASS |
| H17 | 5-flush in hand | 2H 4H 6H 8H + QH | 5 | PASS |
| H18 | 5-flush in crib | 2H 4H 6H 8H + QH [crib] | 5 | PASS |
| H19 | 3 hearts + heart starter | 2H 4H 6H 8S + QH | 0 | PASS |
| H20 | nobs in hand | JC 2H 4S 6D + 8C | 1 | PASS |
| H21 | nobs in crib | JC 2H 4S 6D + 8C [crib] | 1 | PASS |
| H22 | Jack off starter suit | JC 2H 4S 6D + 8D | 0 | PASS |
| H23 | Jack starter is not nobs | 2H 4S 6D 8C + JC | 0 | PASS |
| H24 | 5-J-Q-K + 5 | 5S JH QC KD + 5H | 18 (15s 12, pairs 2, runs 3, nobs 1) | PASS |
| H25 | 3-3-3-3 + 9 | 3S 3H 3C 3D + 9S | 24 (15s 12, pairs 12) | PASS |
| H26 | 7-7-8-8 + 9 | 7S 7H 8C 8D + 9S | 24 (15s 8, pairs 4, runs 12) | PASS |
| H27 | run 5 + flush + nobs, hand | 9H 10H JH QH + KH | 11 (runs 5, flush 5, nobs 1) | PASS |
| H28 | same, crib | 9H 10H JH QH + KH [crib] | 11 | PASS |
| H29 | pairs go by rank, not value | 5S 5H JC JD + KS | 16 (15s 12, pairs 4) | PASS |
| H30 | J-Q-K run, Q-K-A no wrap | JS QH KC AD + 4H | 9 (15s 6, runs 3) | PASS |
| I01–I03 | 29 hand item counts | 5S 5H 5C JD + 5D | fifteen items 8, pair items 6, nobs items 1 | PASS |
| I04 | double-double run items | 4S 4H 5C 5D + 6S | 4 `.run(length: 3)` items with 3 cards each | PASS |
| I05 | crib 5-flush item | 2H 4H 6H 8H + QH | `.flush(length: 5)` item holds 5 cards | PASS |
| I06 | pegging three of a kind item | [4S 4H 4C] | 1 item holding 3 cards | PASS |
| E01–E03 | `heels` | JC / QC / 5D | 2 / 0 / 0 | PASS |
| E04 | `countingValue` | A 5 9 10 J Q K | 1 5 9 10 10 10 10 | PASS |

### Play (pegging)
`[sequence]`, count → expected = actual:
| ID | Case | Result |
|---|---|---|
| P01/P02 | [5,10] and [5,J], count 15 → 2 | PASS |
| P03/P04/P05 | pair [7,7] → 2; three of a kind [4,4,4] → 6; four of a kind [2,2,2,2] → 12 | PASS |
| P06 | [5,5,5] = 15 → 8 (15 2 + three of a kind 6) | PASS |
| P07 | [4,6,5] = 15 → 5 (15 2 + run 3) | PASS |
| P08 | [2,4,3] → run 3 | PASS |
| P09 | [4,5,5] → pair 2 | PASS |
| P10 | [4,5,5,6] run broken by pair → 0 | PASS |
| P11–P14 | [2,3,4] → 3; +5 → 4; +6 → 5; +A → 6 | PASS |
| P15 | [3,4,5,6,7,A,2] = 28 → run 7 | PASS |
| P16 | [4,3,6,5] → run 4 | PASS |
| P17 | [3,4,5,3] = 15 → 5 (15 + run of 4-5-3) | PASS |
| P18 | [2,3,2,4] → run 3 (3-2-4) | PASS |
| P37 | [5,6,7,5,4] → run 4 (6-7-5-4) | PASS |
| P19 | [9,8,7,7] = 31 → 4 (31 + pair) | PASS |
| P20 | [K,7,7,7] = 31 → 8 (31 + three of a kind) | PASS |
| P21 | [K,6,7,8] = 31 → 5 (31 + run) | PASS |
| P22 | [A,10,J,Q] = 31 → 5 (31 + run) | PASS |
| P23 | [K,Q,7,A,A,A,A] = 31 → 14 (31 + four of a kind) | PASS |
| P36 | [K,Q,J,A] = 31 → 2 | PASS |
| P24 | [A,7,7] = 15 → 4 (15 + pair) | PASS |
| P35 | [A,2,3,4,5] = 15 → 7 (15 + run 5) | PASS |
| P25 | [K,9] → 0 | PASS |
| P26 | [7,8,7] → 0 | PASS |
| P28 | [K,A,2] → 0 | PASS |
| P33 | [10,J] → 0 | PASS |
| P30/P31 | empty → 0; single card → 0 | PASS |
| P27 | [J,Q,K] = 30 → run 3 | PASS |
| P29 | [9,2,3,4] → run 3 | PASS |
| P32 | [3,4,5,5] → pair 2 | PASS |
| P34 | [K,K] → pair 2 | PASS |

### Whole-space checks
- **Show, every combination:** all 270,725 four-card hands × 48 starters = 12,994,800, each under hand rules and crib rules. The reference counts 15s with a subset-sum count, and pairs and runs from rank counts. **0 mismatches**; took 100.4 s (about 3.5 µs per `scoreHand`).
- **Score distribution matches the published table exactly** (Wikipedia "Cribbage statistics") in all 30 score buckets: 0 → 1,009,008; 24 → 3,680; 28 → 76; 29 → 4; 19, 25, 26 and 27 → 0.
- **Average score:** 4.7692 under hand rules and 4.7348 under crib rules, both matching the published figures.
- **Pegging fuzz:** 6,921,727 sequences (every legal prefix up to 31) from 1.5M shuffles, half of them limited to a narrow rank window so pairs, three/four of a kind and long runs come up often. The reference detects runs with a rank bitmask. **0 mismatches.**

---

## 3. Scorer contract notes (for whoever writes the game loop)
- `scorePlay(sequence:)` (`CribbageScorer.swift:90-126`) assumes the caller passes **only the cards since the last reset** and a count ≤31. It doesn't score go or last card (see the doc comment, lines 87–89).
- **Missing categories:** `CribbageScoreItem.Category` (lines 14–23) has no `.go` or `.lastCard`, although the comment on `cards` (line 27) mentions a "bare go". Add them, e.g. `case go` and `case lastCard` (1 point, empty `cards`), so the pegging feed can narrate them.
- `scoreHand` (lines 63–74) returns items in this order: fifteens, pairs, runs, flush, nobs, one item per combination. That suits a line-by-line count display.
- `CribbageScore` and `CribbageScoreItem` are only `Equatable`, not `Codable`. Recompute them from cards on the receiving device instead of sending them.
- `scoreFlush` requires `hand.count == 4` (line 191). That holds for 2, 3 and 4 players, since kept hands and the crib are always 4 cards.
- Speed is not a concern for discard-choice evaluation, even brute force (2-player: 15 possible discards × 46 starters ≈ 690 calls).

## 4. Rules problems in `Games/Cribbage/Logic/CribbageGameManager.swift` (not the scorer)
1. **The cut happens before the opponent discards, and the game picks the opponent's discards for them.** `confirmCribDiscard()` (lines 129–144) calls `opponentDiscardToCrib()` (line 138), which throws the opponent's two lowest cards, then `cutStarter()` (line 139). Between two humans this breaks ACC 6.1.a. The state already has `senderDiscardedToCrib` and `receiverDiscardedToCrib` (lines 26–27) to prevent it, but `sendGameState()` always sets both to `true` (lines 208–209). The starter should only be cut once both flags are true.
2. **A game won on heels gets its phase overwritten.** `cutStarter()` → `addPoints` → `resolveGameEnd` sets `phase = .gameEndPhase`, then `confirmCribDiscard()` line 141 sets `phase = .playPhase`, with `isGameOver` still `true`. This triggers whenever the dealer is on 119 or more and a Jack is cut. Fix by guarding with `if !isGameOver { phase = .playPhase }`.

## Sources
- [Pagat: Cribbage](https://www.pagat.com/adders/crib6.html)
- [Wikipedia: Rules of cribbage](https://en.wikipedia.org/wiki/Rules_of_cribbage)
- [Wikipedia: Cribbage statistics](https://en.wikipedia.org/wiki/Cribbage_statistics)
- [ACC Cribbage Tournament Rules, 2020](https://www.cribbage.org/NewSite/rules/rulebook_2020.pdf)