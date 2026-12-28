# Update 4.1.0: Gin Rummy, Crazy 8s and Golf on the shared engine

A plan. Nothing in it is built. Written 27 December 2026 against the working tree of `auto-dev`.

The eight newer games share one session (`Utility/TableSession.swift`) and one message format (`Utility/SeatedTable.swift`):
a table of seats, for two people and for groups alike. Gin Rummy, Crazy 8s and Golf each have their own manager, with one format for two
people and another for groups. 4.1.0 gives those three new engines on the shared session. They run **beside** the old ones:
a game is played to its end by the engine that started it, and the message says which that is.

Paths are relative to `DeckedOut MessagesExtension/` unless they start with `docs/`.

## Before 4.0.0 ships

Two things can't wait for 4.1.0.

1. ~~4.0.0's notice would call a Mau-Mau, Switch or Pesten game "Crazy 8s".~~ Fixed 28 December 2026: the notice looks
   for the variant at `table.variant`, where the shared format will have it, and at the top of the payload.
2. **The files 4.1.0 builds on have never been committed.** `SeatedTable.swift`, `TableSession.swift`, `GameProtocols.swift`,
   `TurnQueue.swift`, `UpdateNoticeView.swift`, and the table and released-games harnesses are untracked. A 4.1 branch or worktree can't start until 4.0.0's
   tree is committed.

From the day 4.0.0 ships, this much is fixed: the names `ginRummy2`, `crazy8s2` and `golf2`; where the variant is; and its four
values (`crazy8s`, `mauMau`, `irishSwitch`, `pesten`). Everything else in the new payloads is still free.

## Decisions for you

The plan below assumes the recommended column.

| | Question | Recommended | The alternative |
|---|---|---|---|
| **D1** | When do *new* games start on the new engine? | In 4.1.0 itself, as you described it. The group bugs only go away once new games stop using the old engines. | 4.1.0 can play the new games but still starts old ones; a later version switches over. Far fewer people meet the notice, but the gain comes a release later. |
| **D2** | How many people play in a big group? | Five, the first to join; everyone else watches. That is one deck, and how Whot, Yaniv and Idiot do it. Gin with 10 cards: four. | More seats with two decks, as today. Needs a card that knows which deck it is from, and new layouts: by the audit's sums, Golf's opponents already outgrow the table from four players. |
| **D3** | Can you knock in group Gin? | No, as today: only with two players. | Yes. Needs rules for who may lay off and who wins an undercut, plus new rules text in every language. |
| **D4** | Switch: does a red Jack cancel a black one in groups? | Yes. The rules page already says so, but today it only works with two players. | As today, and the rules page gets corrected. |
| **D5** | Gin: may you discard the card you just took from the discard pile? | No, the standard rule. Today it is a free pass. | As today. |

D1 has a catch in groups: every seat must be filled before play starts, so one member who hasn't updated holds up a new game
until they do. That is an argument for the alternative, or for giving 4.0.0 some weeks first.

## Who sees what

| Version | A game from an old engine | A game from a new engine |
|---|---|---|
| 3.4.0 to 3.9.0 | plays | "New game! Update your app to play!" |
| 4.0.0 | plays | the update notice, with the game's name and card |
| 4.1.0 | plays, on the old engine | plays |

A game never changes engine half-way. The two formats don't hold the same things: the old one has no record of the turn before last,
and in two-person games doesn't say who is who. A sender also can't know what version the other person has.

## How the two run side by side

**The message decides.** `GameType` gets three cases, and everything that opens a message already goes through it:

```swift
case crazy8s                  // the old engine: Crazy8sManager
case crazy8s2 = "crazy8s2"    // the new one: Crazy8s2Manager
```

**The menu shows one game.** It keeps `.crazy8s` for its art, title, wins and rules. One function says which type a new game is
created with, so D1 is one line per game:

```swift
var typeForNewGames: GameType  // .crazy8s → .crazy8s2
var menuType: GameType         // .crazy8s2 → .crazy8s, for titles, art, rules and play counts
```

The first belongs in the menu's callback, not in `createGame`. Then a debug build can still start an old game to test against.

**The code sits in folders of its own:** `Games/Crazy8s2/`, `Games/Golf2/` and `Games/GinRummy2/`, each with `Logic`, `UI` and
`TranscriptViews`. Folder, type and wire name match (`Crazy8s2Table`, `Crazy8s2GameManager.swift`), which is what the test tools expect.

**The old three get bug fixes only.** The exceptions are things both engines need, moved without being changed:
`Crazy8sVariant` and the two Switch Jack tests leave `Crazy8sManager.swift` for a file of their own.

### Every place that picks a game

In `MessagesViewController.swift` unless it says otherwise. "Silent" means it compiles without the new case and then does the wrong thing.

| Place | What the new types need |
|---|---|
| `extractGameInfo` | Nothing: it reads the name |
| `rebuiltGame(named:)` (`GameProtocols.swift`) | Drop a name once its game exists; keep the ones that don't ship yet |
| `decideTranscriptView` | One case each: the bubble decides for itself, as `WhotTranscript` does |
| `engine(for:)` | One line each |
| `presentGameView` | One branch each. **Silent:** without it, tapping the bubble does nothing |
| `createGame` | One case each: the new manager, then the old case's caption and picture |
| `sendGameMove` (two switches), `sendJoinMessage` | Share the old case by switching on `menuType`; a shared-session game words its own summary and ending already. **Silent:** join has a `default` |
| Crazy 8s captions (invite, turn, win, join) | **Silent:** all four read `Crazy8sManager.shared.variant`. A new game would be named after whatever the *old* manager last played |
| `PlayTracker` | **Silent:** counts by wire name, so the menu would forget which game is played most. Count under `menuType` |
| `WinTracker`, `GameCenterManager` | Nothing: they count by title, once per game. Don't add titles, or wins count twice |
| `RulesView`, `MenuGame`, `DeckInviteChant` | Nothing, if they are given `menuType` |
| `is1v1` in the URL | Still written, read by nobody for these games |

Saved records are kept under each game's own session id, so old and new can't mix them up.

## The three engines

Each is a plain value with rules and nothing else, like `WhotTable`: it deals from a seed, takes one decision at a time, and returns
the steps to animate. Play stays as it is today except where a difference is named.

### Crazy 8s (first)

- **Table:** variant, hands, stock, discard pile, called suit, direction, cards drawn this turn, turns taken per seat, whose turn, winner.
- **Decisions:** play a card (with a suit, for a wild one); draw one card.
- **Automatic, as today:** 7 cards for two players, 5 for more. Three draws and still nothing to play passes the turn. A +2 is
  answered for you if you hold one, and whoever can't answer draws the lot. With two players a skip or a cancelled Jack
  gives you another turn. Pesten's 7 plays again. In Mau-Mau no Jack goes on a Jack. Your last card always wins.
- **Different:** D2, D4. And one gap closed: if nobody can play and there is nothing left to draw, today everyone passes for ever. The game
  will end there; fewest cards wins, then the lowest count. Very rare.
- **Model:** Whot (`WhotEngine`, `WhotGameManager`, `WhotGameView`), the closest game by far.

### Golf (second)

- **Table:** six cards per seat and which are face up, stock, discard pile, the card in hand and where it came from, who went out, winners.
- **Decisions:** draw from the stock; take the discard; swap with a slot; discard the drawn card (only one from the stock).
- **Automatic, as today:** whoever turns up their sixth card has gone out, and everyone else gets one more turn. Then all cards turn
  over and the lowest score wins. Whoever went out loses a tie; two others who tie both win.
- **Different:** D2. A draw is final. Today you can draw, collapse, tap the bubble again and take the discard instead.
- **Model:** Yaniv for the draw and discard; Golf's grid is its own.

### Gin Rummy (last)

- **Table:** hand size, hands, stock, discard pile, the card just drawn and where from, whose turn, and the result (gin, knock or undercut).
- **Decisions:** draw from the stock; take the discard; discard a card, knocking or not.
- **Automatic, as today:** a full hand of melds wins on the discard. With two players you can knock at 10 or less, with 7 cards or 10;
  layoffs and undercuts are worked out for you. The discard pile is shuffled back in when the stock runs out.
- **Different:** D2, D5, and a draw is final, as in Golf. A hand dealt already complete (about 1 in 300,000) wins on its first discard, not
  before anyone has moved.
- **Shared with the old engine:** `MeldValidator.swift`, unchanged. It fails with two identical cards, which one deck rules out.
- **Last because** the melds and the knock are the hardest to draw, and its two-person game is the one with the least wrong today.

### What all three need

- **The order of your hand.** In Gin and Crazy 8s you can drag and sort your cards, and today that order travels in the message. A table can't
  carry it, so it becomes a record on the device, with drawn cards at the end. None of the shared games has this yet: it goes
  in `TableSession` once, for both. On a second device the hand starts unsorted. It also opens the way to rearranging while you wait, which is on the backlog.
- **Views.** New ones that look like today's. The old ones can't be shared: the main view of each reads 24 to 35 of the old manager's
  fields, and they hold its animation triggers. Reused as they are: cards, piles, rules, win screen, the invite's hand, and the hand in the bubble.
- **VoiceOver.** Every step is spoken, as in the newer games. Those lines are most of the new strings, in all 28 languages of the catalog.
- **Achievements.** The same ones: Crazy 8s' four discards and the win on the 8th turn, Golf's score of 0 and all royals, Gin's single run.
- **Payload size.** The limit is 5,000 characters. Whot's longest is 2,224 at five seats, measured. My estimates for five seats are Crazy 8s 3,500
  (at four decisions a turn), Gin 2,800 and Golf 2,500. A Crazy 8s turn can be longer than that, so its decisions should be written
  compactly, and the harness has to show the longest.

## What it settles, and what it doesn't

From [the audit of the released games](../audit/released-games.md), for games started on the new engines:

- **Gone with the shared session:** the join races and false join notices (S1, S2, S5), a turn done over by collapsing (S4), and watching
  without a seat (G7). Someone who missed several turns is shown each of them. In a two-person chat a second device or a reinstall keeps its seat.
- **Gone with one deck and five seats (D2):** five players with 10 cards (G1), twins (G5, C8, F9), and most of Golf's overflow (F7), which
  the new layout still has to prove at five.
- **Gone because the table names the winner:** the blank seat, the glow and the wrong caption in Golf (F4, F8).
- **Not settled:** starting with whoever has joined (the other half of S3). It would serve all eleven games and is a piece of work of its own.

Old games keep whatever the 20 fixes left, until they are finished.

**What it costs.** Judging by Whot, about 3,700 lines per game, some 11,000 in all, and nothing can be removed in return. People on 4.0.0 and
older go on starting old games, and everyone they play with has to be able to answer. The old managers stay until hardly anyone is on
4.0.0. When they do go, their messages need a notice that says the game is too old, not "Update your app".

## Steps

On a branch of its own, started once 4.0.0 is committed. Each step ends with `docs/testing/typecheck.sh` clean for Debug and Release, and
`docs/testing/released-harness/run.sh` as green as before it.

1. **Groundwork.** `menuType` and `typeForNewGames`; captions that ask the game being sent for its variant; play counts by
   `menuType`; `Crazy8sVariant` in its own file; the hand-order record; the test scripts told the new names. No new game type yet.
   *Done when:* nothing about the app has changed.
2. **Crazy 8s.**
   1. The engine and its tests, including the parity test below. *Done when:* thousands of games for each variant at 2 to 5 seats finish and agree with the old rules.
   2. The manager and its self-play. *Done when:* the table harness and the session walk pass at every chat size.
   3. The table, the bubbles and VoiceOver, side by side with today's. *Done when:* the render sheets hold up in English, German and Arabic, at the largest text, for 2 to 5 seats.
   4. The new `GameType` case and every place in the table above. *Done when:* both engines' games can be open in one conversation, seen on a simulator.
   5. The new strings translated.
3. **Golf,** the same five parts.
4. **Gin Rummy,** the same five parts.
5. **Release.** Switch new games over (D1), a chat with 3.9.0, 4.0.0 and 4.1.0 in it, and the phone pass: bubbles, sends and the notice can't be seen on a simulator.

**A game that isn't ready stays out.** Its `GameType` case goes in at part 4 of its step and not before. A build that knows the name but plays an
unfinished version would misread the finished one for good; that is how the eight newer games came to need a "2" in their names. If 4.1.0 ships with only Crazy 8s, it goes on showing
the notice for `golf2` and `ginRummy2`.

## Tests

| Tool | What it adds here |
|---|---|
| **Parity** (new, in `docs/testing/released-harness`) | Gives the old manager and the new engine the same deal and the same moves, and compares hands, top card, suit, turn and winner after every turn. The only differences allowed are the ones named above, and the shuffle when the stock runs out |
| `docs/testing/table-harness` | Whole games with lost sends, closed apps, join races and doctored payloads |
| `docs/testing/session-walk` | Two devices each, interrupted anywhere |
| `docs/testing/render` | Every screen and bubble, in any language, beside today's |
| `docs/testing/released-harness` | That the old engines still play as they did |

Before trusting a green run, break a rule on purpose and see it go red.
