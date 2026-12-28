# Audit, December 2026

What was looked at, what was changed, and what is still open before the eight unreleased games ship.
Nothing here is committed. Cribbage is switched on in `Views/MainMenuView.swift` for 4.0.0; the other seven are still off.

| Document | What is in it |
|---|---|
| This page | Scores before and after, what was checked, what only a device can settle, the decisions left to you |
| [shared-code-review.md](shared-code-review.md) | The new shared base for the eight games and the host: 28 findings and their fixes |
| [released-games.md](released-games.md) | Gin, Crazy 8s, Golf: verified bugs, and 20 fixes that don't change what is sent, all made for 4.0.0 (its first section) |
| [unification.md](unification.md) | Can the 1v1 and group code be one? |
| [assets.md](assets.md) | Sizes, formats, and what art the new games still need |
| [features.md](features.md) | Feature list, in order |
| [host.md](host.md) | The first review of `MessagesViewController.swift` and the shared utilities |

`released-games.md`, `assets.md`, `features.md`, `host.md` and the body of `unification.md` describe the code as it was
on 24 December, before the changes.

## Scores

Out of 10. "Before" is what the first readers gave (three readers per game; not all gave a number). "Now" and "if the
device pass is clean" come from the last independent reviewer of each game, who had not written the code. They hold
"now" down mainly because nobody has seen these builds move on a phone.

| Game | Before, 1v1 | Before, group | Now, 1v1 | Now, group | If the device pass is clean, 1v1 / group |
|---|---|---|---|---|---|
| Hearts | could not start | 4 | needs 4 people | 8.5 | – / 9.5 |
| Euchre | none given (6 blockers) | none given | needs 4 people | 8.5 | – / 9.5 |
| Spades | none given (6 blockers) | none given | needs 4 people | 8.3 | – / 9.3 |
| Whot | 6 | 2 | 8 | 8 | 9.5 / 9.5 |
| Idiot (and Vändtia) | 4 | 4 | 8.5 | 8 | 9.5 / 9 |
| Scopa | 6 | 3 | 8.6 | 8.4 | 9.4 / 9.3 |
| Yaniv | 3 to 6 | 3 to 6 | 8.4 | 8.2 | 9.3 / 9.1 |
| Cribbage | 7 to 8 | 5 to 6 | 8 | 8.5 | 9 / 9 |

The first audit counted 30 blockers and 105 majors (one defect can be counted by more than one reader). The last
reviewers found no blocker and no major in any of the eight.

After those last scores, the small things the reviewers had listed were fixed too: the table steps back behind the win
card, seat names on both sides are the same size, the loser of a two-person game is no longer told "You won", a gain in
Cribbage no longer squeezes the team's name, Yaniv's round line returns when the win card is closed, the page dots no
longer cover the rules, and "Your turn!" in Hearts stands out. The scores were not given again.

An independent reviewer then tried to break that last set of edits. No blocker or major; two minor problems, both fixed:
the rules card in the compact menu had lost its last lines (it would have shown in Gin, Crazy 8s and Golf too), and a
double tap on "Yaniv!" closed the round's results at once.

## What was checked, and how

All of this was run again on the final code, 27 December. How to run each tool is in [../testing/README.md](../testing/README.md).

| Check | What it covers | Result |
|---|---|---|
| Rules engines, all eight games | Random and scripted hands against the written rules | About 411 million checks, 0 failures |
| Cribbage hand scorer | 77 hands with known scores | 77 of 77 |
| Whole games through the real managers | Chats of 1 to 6 people. For each size, 40 games twice with lost messages, closed apps, join races and doctored messages, and 100 games without trouble. Vändtia too | All complete, 0 failures |
| What each device has seen | Several people with one and two devices each, killed and reopened part of the way. Stops before a game ends | 16 of 16 runs |
| Idiot's layout, input and playback; Yaniv's manager | The parts pictures can't settle | All pass |
| Type-check | Debug and Release | 0 errors |
| Full Xcode builds for the simulator | Debug and Release | Both succeed, no warning from this code |
| Pictures of every screen | English, German, Arabic, Hebrew, Russian and Swedish between them, normal and largest text; Idiot also on a very short screen | Looked at; the flaws found are fixed |

## What nobody has seen

Simulator access was asked for twice and not answered, so none of this has run inside Messages, on a simulator or on a
phone. The pictures are the real views drawn on the Mac, standing still. Still open:

- everything that moves: card flights, sweeps, counts changing, the drawer being pulled up mid-animation
- touch: how the buttons and the raised cards feel, haptics
- VoiceOver, Button Shapes and Reduce Motion as the system applies them
- a real send, a failed send, a real group chat, someone's second device
- how the blur behind the win card runs on an old iPhone (many cards are blurred at once)

[per-game-checks.md](per-game-checks.md) lists what to look at in each game. The seven questions about Messages itself
are at the end of [shared-code-review.md](shared-code-review.md). `TableSim` (Debug builds on a
simulator) plays every seat of a chat in turn with the real screens, but no real message is sent.

## Changes that also reach Gin, Crazy 8s and Golf

Their own code was not touched in this round (it was right after, for the 20 fixes in released-games.md), and what they
send is the same. They do share these:

- The host: see findings 6, 8, 9 and 10 in shared-code-review.md. Each replaces a crash or an unreadable message.
- Rules card: 40 points taller when open, so the page dots no longer lie over the text. The menu's card is as it was.
  The title stays on one line at large text sizes.
- "Join Game" button: a one-word title stays on one line (the Russian one was too wide at normal size).
- Captions under the bubbles and the "move wasn't sent" notice stop growing at the very largest text sizes.
- Translations: a typo in the Norwegian Crazy 8s rules, and two Turkish captions in Crazy 8s whose ending didn't fit
  every name the game goes by.

## Decisions for you

1. **Which game first.** Cribbage has art and works with two people, so it is the natural one. All eight share one
   base, so a device pass on Cribbage tests most of what the others stand on.
2. **How long games are.** A game is one message per turn: 100 to 170 in Cribbage, 170 to 220 in Scopa, 210 to 230 in
   Euchre, about 600 in Hearts, 580 to 650 in Spades, 500 to 730 in Yaniv, 50 to 80 in Whot, 140 to 270 in Idiot. For a
   group chat, Hearts, Spades and Yaniv are very long. Each target is one number, but it has to be chosen (or offered as
   an option) before the first release.
3. **Whether everyone must join.** A group table waits until its seats are full. "Start with who's here" would fix the
   released games too (released-games.md S3, features.md 2.1).
4. **Rules that people play differently.** Whot (does a 14 give another turn, do stars count double), Idiot (picking up
   by choice), Yaniv (what is shown at a call), Euchre (no forced dealer). All are listed in per-game-checks.md.
5. **A few translations** where both words are right, such as the name of Hearts in German, Dutch and Danish.
