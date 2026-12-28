#!/bin/zsh
# Plays whole games of one card game through its real manager on the Mac, with no simulator: a chat of N people
# creating, joining, taking every turn and finishing, each message handed on as its payload. See README.md.
# usage: docs/testing/table-harness/run.sh <cribbage|spades|hearts|euchre|idiot|scopa|whot|yaniv> [--games N] [--players 2,3,4,5,6] [--seed S] [--plain] [--verbose] [--stop]
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../DeckedOut MessagesExtension"
game="$1"; shift || { echo "usage: run.sh <game> [options]"; exit 2; }
case "$game" in
  cribbage) dir="Cribbage"; manager="CribbageManager" ;;
  spades)   dir="Spades";   manager="SpadesManager" ;;
  hearts)   dir="Hearts";   manager="HeartsManager" ;;
  euchre)   dir="Euchre";   manager="EuchreManager" ;;
  idiot)    dir="Idiot";    manager="IdiotManager" ;;
  scopa)    dir="Scopa";    manager="ScopaManager" ;;
  whot)     dir="Whot";     manager="WhotManager" ;;
  yaniv)    dir="Yaniv";    manager="YanivManager" ;;
  *) echo "unknown game: $game"; exit 2 ;;
esac
BUILD="$HERE/build/$game"; mkdir -p "$BUILD"
REGISTRY="let harnessEngine: any (GameEngine & TableSimPlayable) = $manager.shared
let harnessGameType = GameType.$game"
[[ -f "$BUILD/Registry.swift" && "$(<"$BUILD/Registry.swift")" == "$REGISTRY" ]] || print -r -- "$REGISTRY" > "$BUILD/Registry.swift"
# A game whose manager needs a stand-in that only it uses keeps it in src/shims/<game>/ (src/Shims.swift is shared).
sources=("$EXT/Utility/CardDef.swift" "$EXT/Utility/GameProtocols.swift" "$EXT/Utility/TableSimPlayable.swift"
  "$EXT/Utility/SeatedTable.swift" "$EXT/Utility/TableSession.swift"
  "$EXT/Games/$dir/Logic/"*.swift "$HERE"/src/*.swift "$HERE"/src/shims/$game/*.swift(N) "$BUILD/Registry.swift")
# Compiled only when a source (or this script) is newer than the binary, or a file was added or removed.
newest=$(stat -f %m "${sources[@]}" "$0" | sort -n | tail -1)
listing="${(F)sources}"
if [[ ! -x "$BUILD/harness" || $(stat -f %m "$BUILD/harness") -le $newest || ! -f "$BUILD/sources.txt" || "$(<"$BUILD/sources.txt")" != "$listing" ]]; then
  # Built for Mac Catalyst, so the managers' own "import UIKit" resolves and the binary still runs on the Mac.
  SDK="$(xcrun --sdk macosx --show-sdk-path)"
  nice -n 15 swiftc -O -D DEBUG -target arm64-apple-ios17.0-macabi -sdk "$SDK" \
    -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift" -L "$SDK/System/iOSSupport/usr/lib/swift" \
    "${sources[@]}" -o "$BUILD/harness.$$"
  mv -f "$BUILD/harness.$$" "$BUILD/harness" # in one step, so a run started meanwhile never sees half a binary
  print -r -- "$listing" > "$BUILD/sources.txt"
fi
# The same seed plays the same games: Swift otherwise orders sets and dictionaries differently in every process.
# At low priority, so a long run never slows whatever else the Mac is doing.
SWIFT_DETERMINISTIC_HASHING=1 nice -n 15 "$BUILD/harness" "$@"
