# Pictures of the tables, without a simulator

Draws a game's real SwiftUI views on the Mac and saves them, all of them again on one labelled sheet. It is for looking: cards over buttons, cut text, a ring through a badge, a panel in the wrong place. The game is played by its real manager from a seed, and each picture is taken the first time the table is in the state it shows, so the same seed gives the same pictures.

```sh
docs/testing/render/run.sh hearts
docs/testing/render/run.sh all                                       # the eight games, one after the other
docs/testing/render/run.sh spades --width 320 --lang en,de,ar        # languages as in Localizable.xcstrings
docs/testing/render/run.sh euchre --text largest --out ~/Desktop/euchre
docs/testing/render/run.sh yaniv --only "round results,your turn"    # only pictures with these words in their name
docs/testing/render/run.sh scopa --seed 7 --height 700 --dark
docs/testing/render/run.sh cribbage --folded                         # an iPhone Duo's sheet: --narrow (shut), --sideways (shut, on its side), --open, --folded (half folded)
IDIOT_VARIANT=vandtia docs/testing/render/run.sh idiot
docs/testing/render/run.sh notice --lang en,de,ar                    # the update notice, its bubble and its screen
```

Games: cribbage, spades, hearts, euchre, idiot, scopa, whot, yaniv. Without `--out` the pictures go to `docs/testing/render/build/pictures`, which git ignores: `hearts-en-375-default.png` is the sheet and `hearts/en-375-default/` has each picture at 2x. With `--only` the sheet is called `…-part.png`, so it doesn't replace the full one. A game takes a minute or two if its sources changed and about half that if not; the first run also compiles the asset catalog.

Drawn for every game: joining, the lobby, the table on the player's turn and on another seat's, every kind of input (bid, pass, discard, shape picker, raised cards), moves being shown, each results panel, the notice for a move that wasn't sent, the end for a winner, a loser and someone watching, the message bubble from the invite to the end, and the rules. Games for two or three people are drawn at those sizes too. If a state isn't reached in 40 games the run says `NOT REACHED`. If a view brings the program down, the run says at which picture; the same view would most likely bring down the app.

The table is 375 x 790 because that is what the app lays every table out at; on a smaller screen it is scaled down (`MessagesViewController`). An iPhone Duo's sheets have shapes of their own (`TableShape`); the four options for them stand in for the simulator's fold, the space the system keeps at the side of a shut one, and the size each table ends up with there.

## How it works

- `run.sh` compiles the art, the strings and the game for Mac Catalyst (no xcodebuild), one process at a time at low priority, and only when something changed. The binary has a home folder of its own in `build/`, and its settings are kept in memory: nothing reaches the real ones, iCloud, the store or Game Center. `build/` can be deleted at any time.
- `prepare.py` copies the game's sources and the shared ones to `build/` and changes the copies where a picture off screen needs it. If the text a change replaces is no longer there, nothing is drawn and the message says which change to bring up to date.
- `src/Stage.swift` takes the pictures, `src/Chat.swift` plays the games, `src/StandIns.swift` has what is drawn in place of what can't be.
- `src/games/<game>.swift` lists the game's pictures. To add one, give it a name, who is looking, when, and what they tap first.

The managers are driven through `TableSimPlayable`, like the table harness; its `Shims.swift` is compiled in as well.

## What it cannot show

- **Text sizes.** The Mac doesn't grow text with the setting, so for `--text largest` every text style gets the size Apple's table has for the iPhone. Line breaks can differ by a word.
- **Glass.** The close button on the win screen is a plain disc, and the glint on the trophy isn't drawn. Blurred panels are the Mac's blur, a shade different from the phone's.
- **Anything a view keeps to itself until it is touched:** the rules over a table, Spades' message for a card that can't be played, Scopa's last round brought back from the score board, the win screen closed. No touches are sent, so it also can't tell whether a button can be reached.
- **The rules' title and close button**, which the system draws in a bar over them.
- **Scrolling.** The rules and long panels are drawn from the top and cut where they end; on a phone they scroll.
- **Movement.** A picture taken while moves are shown is one instant of it, and a text that changes does so at once instead of fading. If the Mac is so busy that it was taken late, the run says so.
- **What Messages puts around it:** the safe areas, the title bar, the real width of a bubble (270 pt here), its rounded corners.
- **VoiceOver, button shapes, Reduce Motion** and the other settings.

A fault seen here is worth checking on a simulator before it is fixed if it involves any of these.
