# Testing the table games

Six tools. None of them needs a device, and only the last needs a simulator.

| Tool | What it proves | Time |
|---|---|---|
| `docs/testing/typecheck.sh` | The whole extension compiles | about a minute and a half |
| `docs/testing/table-harness/run.sh` | Whole games finish, at every chat size, through lost messages, closed apps and join races | seconds to minutes |
| `docs/testing/released-harness/run.sh` | The same for Gin Rummy, Crazy 8s and Golf, and against the versions people have: one check per fix, whole games, and chats where some have updated and some haven't | under a minute per game |
| `docs/testing/session-walk/run.sh` | Nothing is shown twice or never shown, no move is lost and no game rewinds, when each person may have two devices and closes, collapses or is interrupted at any step | a minute or two per game |
| `docs/testing/render/run.sh` | What each screen, bubble and rules page looks like, in any language and at the largest text: pictures of the real views, on one sheet per game | a minute or two per game |
| TableSim (in the simulator) | The real views, animations and bubbles, with a whole chat on one simulator | as long as you watch |

The table games are the ones built on `TableSession` (`DeckedOut MessagesExtension/Utility/TableSession.swift`):
Cribbage, Spades, Hearts, Euchre, Idiot, Scopa, Whot and Yaniv. Gin Rummy, Crazy 8s and Golf predate it and
have a harness of their own.

## typecheck.sh

```
docs/testing/typecheck.sh                    # every error in the extension
docs/testing/typecheck.sh Hearts             # only diagnostics under a path containing "Hearts"
docs/testing/typecheck.sh --release          # without DEBUG, as the App Store build compiles it
docs/testing/typecheck.sh --release Hearts
```

Runs `swiftc -typecheck` over every Swift file of the extension for the simulator, with `DEBUG` set unless
`--release` is given (then the table tester and every `#if DEBUG` block are absent, so anything outside such a
block that leans on one is found). It checks a copy of the sources taken when it starts and is not stopped by the
first file with errors, so a file saved meanwhile can't spoil the run and "0 errors under Hearts" means
Hearts was compiled; the summary line says how many files it compiled. It writes no derived data, so several
can run at once. The full `xcodebuild` is still the last word: it also compiles the asset catalog and links.

## The table harness

```
docs/testing/table-harness/run.sh <game> [--games N] [--players 2,3,4,5,6] [--seed S] [--plain] [--verbose] [--stop]
```

`<game>` is `cribbage`, `spades`, `hearts`, `euchre`, `idiot`, `scopa`, `whot` or `yaniv`.

It compiles the game's real manager and engine (`Games/<Game>/Logic/*.swift`) with the shared session files for
Mac Catalyst, and plays whole games in a chat of N people: one creates, the others join, everyone takes every
turn, and each message is handed on as the payload its URL would carry. Views are not compiled; UIKit, sounds,
haptics and win tracking are stand-ins (`src/Shims.swift`, and `src/shims/<game>/` for anything only one game
needs).

Each game plays itself through `simAutoplay()` in `Games/<Game>/Logic/<Game>TableSim.swift` (debug builds
only). It must reach every decision through the same functions the views call, one tap at a time, or the
harness proves nothing about the decisions it skips.

Options:

- `--games N`: games per chat size (default 200).
- `--players 2,3,4,5,6`: chat sizes to try. A size the game can't be created in reports `notCreatable`. `1` is
  texting yourself: one person plays both sides by tapping the received copy of each message. It runs without
  the extra checks below, which model separate devices.
- `--seed S`: everything is reproducible from the seed; a failure prints the seed of the game that failed.
- `--plain`: only create, join and play. Without it every game also gets the extra checks.
- `--verbose`: print every tap and message. `--stop`: stop at the first failure.

The extra checks, applied at random moments in every game:

- a move tried out of turn, and on a bubble that is no longer the newest;
- the same message delivered again, an older one delivered late, and a payload that is garbage;
- the extension closed mid-turn and reopened, with or without the process being killed;
- a participant who opens nothing for many turns and then opens only the newest message;
- a send that never leaves the device, one that is only staged, one deleted from the input field and one that
  Messages reports late, each followed by the resend;
- a join that never leaves the device;
- copies of real messages with one number pushed far out of range, or a list one item short or long, which must
  be refused or lived with (`--no-tampering` leaves these out);
- two people joining at once;
- Messages handing back an older message after a newer one was sent.

What it reports, by name:

| Name | Meaning |
|---|---|
| `STALL` | Someone opened the newest message and nobody can act |
| `FORK` | A turn was sent after a later turn of the same game already had been |
| `LOST MOVE` | A move never left the device and can't be sent again, or was sent twice |
| `LOST JOIN` | A join never left the device and its sender is still shown as seated, or is told two people joined at once |
| `SEATED WITHOUT A TAP` | Someone was given a seat by opening a bubble, without pressing Join |
| `QUIET SEAT AT AN OPEN TABLE` | A Join sent no message at a table smaller than the chat, where two people could both take the last seat |
| `LOST INPUT` | Decisions of a turn that wasn't finished, or what the game was holding picked but not yet played (whatever its `stashExtra()` returns: raised cards, a bid, a half-built combination), were gone after closing and reopening (also tried by way of the message from before, as Messages can hand it back after a relaunch) |
| `REWOUND` | Handed the message from before, the game went back to it though this device had already had the newer one open |
| `BUG: ...` | The game's own self-play tried a tap the game has to refuse, and the game took it (a TableSim extension reports it by answering with a line that starts `BUG:`) |
| `CRASHED` | The process died, with what it was doing. On a tampered copy: the game's `isWellFormed` let through a value its engine then trapped on (every number the engine adds to or indexes with needs a bound there) |
| `OUT OF TURN` | Someone the game is not waiting on could act |
| `STALE BUBBLE` | Someone reopened a message they had already moved from and moved again |
| `NOT SHOWN` / `SHOWN AGAIN` | Someone catching up missed a turn's animation, or saw one twice. A sender who closed before their own move had played out has to be shown it on the next open |
| `SEEN STEPS SHOWN AGAIN` / `STEPS NOT SHOWN` | Someone closed part of the way through a turn, their own or anyone else's, and the next open queued more of that turn than was left of it, or less. The harness has a sender watch all, part or none of their own move before closing, and someone the game is not waiting on watch part of a catch-up and close. A turn of several taps has steps the player watched before the last tap sent it: those are not shown again |
| `LOST STEPS` | A message arrived while someone was still watching the one before, and what waits on their screen is not the rest of that plus the new turn |
| `REDELIVERY` | An old or broken message changed the game |
| `FALSE ALARM` | "Your move wasn't sent" appeared for a move that was |

When a game ends, every participant opens the last message: all of them must see the same result, exactly one
win must be recorded on the winner's device and none anywhere else, a participant without a seat is never shown
as a winner, and nobody can still act.

A run ends with `ok` or `FAILED`, and per chat size: games completed, messages per game, the longest URL (the
limit is 5,000 characters), how many lost sends and lost devices the games survived, how many opens had more
than one turn to show, how often someone closed part of the way through a move that had arrived as they watched,
and "own moves out of a payload's reach": times a sender came back to a move of their own
they had not seen land when no message carried it any more (a seat that sits a hand out can be away for any
number of turns, so it is counted and not failed; with the old limit of `2 x seats - 2` turns a payload it was
about 20 times in 8 four-seat games of Hearts, now 0).

Before trusting a green run of a changed game, break something on purpose (skip a guard in a scratch copy) and
confirm the harness goes red.

## The released games' harness

```
docs/testing/released-harness/run.sh checks [--only S6]
docs/testing/released-harness/run.sh <gin|crazy8s|golf> [--with new|old|mixed] [--games N] [--players 2,3,4,5,6] [--seed S] [--no-overlaps] [--verbose]
docs/testing/released-harness/run.sh --old <git ref> ...
```

Gives everyone in a chat a device of their own: a real manager, its settings, and the part of the view that decides when
a card lands. It runs on a clock of its own, so nothing waits for real. The managers in people's hands (`main`, or
`--old`) are compiled beside today's under other names, and the two only ever exchange payloads.

- `checks` sets up the situation of each fix in `docs/audit/released-games.md` and says whether the released managers and
  today's get it right. The first column is meant to say `WRONG`: it shows that the check can tell. Only the first
  `S1` for Crazy 8s is right in both: it never had that bug.
- A game's name plays whole games: joining, leaving mid-turn, closed apps, one's own last move opened again, some people
  with Reduce Motion, and moves arriving while the last one is still being shown (`--no-overlaps` leaves those out). After every turn no card may have appeared or vanished, nobody else's hand may have changed but by
  what the turn did to it, and every open table must match what was sent; at the end there is one winner (Golf can tie),
  counted once. In `mixed` chats each problem names the version it happened on, so look for `new:`. The first problem
  ends a game, and a released device nearly always has one, so few mixed games reach their end.

What it can't show: the drawing itself, and anything Messages does on its own.

## The session walk

```
docs/testing/session-walk/run.sh <game> [--people 2|3|4|5] [--devices 1|2] [--games N] [--seed S] [+old +lose +crash +wipe] [-v]
```

The harness plays one device after another through a single manager. The walk gives every device a manager and
saved records of its own and lets them all live at once, so it reaches what the harness can't: a person with an
iPhone and an iPad (`--devices 2`), one device half-way through a catch-up while another plays the same turn, a
drawer pulled down while moves keep arriving. It keeps its own account of every animation step each device has
shown, and after each event compares it with what the game has queued. It does not play games to the end (that
is the harness's job): each is a few thousand random events.

The troubles are all on unless some are named: `+old` Messages hands back the message tapped before, `+lose` some
moves never leave the device, `+crash` the extension is killed without warning (a card
picked but not played may then be lost, but nothing shown may be shown again), `+wipe` a device loses its
records. `--no-trouble` turns them off. `-v` prints every event of every device.

| Name | Meaning |
|---|---|
| `SEEN STEP AGAIN` | A step this device has already shown is queued again |
| `NOT SHOWN` | A step the opened message carries was never shown here and isn't queued |
| `QUEUE` / `TABLE` | What is queued isn't the end of the game's steps, or the table on screen isn't where the queue starts |
| `REWOUND` | A device went back to an older turn than one it has had, including one played on the person's other device |
| `LOST DECISIONS` / `LOST INPUT` / `LOST MOVE` | Part of a turn, picked cards, or a move that never left are gone after closing |
| `FORK` | Two different versions of the same turn went out |
| `NOBODY MOVED` | Nobody could act for 600 events |

It copies the game's `Logic` folder and changes two lines of the copies (so that each device can have a manager and
settings of its own), and stops with a message if those lines are no longer there.

## Pictures of every screen

```
docs/testing/render/run.sh <game|all> [--lang en,de,ar] [--text default|largest] [--width 375] [--only "results,your turn"]
```

Plays a seeded game through its real manager, draws its real views off screen and puts every picture on one labelled
sheet in `docs/testing/render/build/pictures`. Nothing is judged: someone has to look. It does stop if a view brings
the program down, which is how a crash in Scopa's bubble was found that the type-check and the harness could not see.
What it can't show (movement, touches, glass) is listed in `docs/testing/render/README.md`.

## TableSim

Debug builds on the simulator only (`Utility/TableSim.swift`). The simulator can't send an iMessage, so with a
config file in place TableSim stands in for the conversation: each message the extension would send is written
to a folder on the Mac and handed to the next person, and the simulator becomes that person. Everything on
screen is real.

Write `/tmp/deckedout-tablesim/<simulator UDID>.json`, then open the extension in Messages on that simulator:

```json
{ "create": "yaniv", "players": 3, "mode": "hotseat", "autoplay": true, "nonce": 1 }
```

| Key | Default | Meaning |
|---|---|---|
| `create` | none | A game's name (`hearts`, `yaniv`, ...). Created whenever `nonce` changes |
| `players` | 2 | People in the chat. 2 is head to head (no lobby); 1 is texting yourself |
| `mode` | `hotseat` | `hotseat`: one simulator is everyone in turn. `multi`: one simulator per person, `me` says which |
| `autoplay` | true | The game plays itself. Set false to play every seat by hand |
| `fast` | false | Skip every animation |
| `tick` | 0.6 | Seconds between autoplay taps |
| `rotateDelay` | 1.5 | Hotseat: how long the sender's own screen stays up after sending |
| `peek` | none | Hotseat: hold on this participant's screen until removed |
| `paused` | false | Stop the clock |
| `inPlace` | false | Hotseat: deliver each move while the previous one is still open, as `didReceive` does |
| `maxPosts` | none | Autoplay stops after this many messages |
| `handSize` | 7 | For games that take one |
| `nonce` | 0 | Change it to start over |

The log is `/tmp/deckedout-tablesim/<UDID>.log`, the current state `<UDID>.status.json`, and the messages
`/tmp/deckedout-tablesim/tables/<table>-<nonce>/`. Delete the config file to get the normal extension back.

## Adding strings

```
scripts/merge_strings.py fragment.json [more.json ...] [--check]
```

Adds keys and their translations to `Localizable.xcstrings`, written exactly as Xcode writes it. The fragment
format is in the script's header. `--check` reports missing languages and writes nothing.
