#!/bin/zsh
# Many devices, one or two for each person, play one card game while they open, half-watch, collapse, close, are
# killed, and get messages late, in place or handed back. Each has its own manager and its own saved records.
# A separate account of every animation step each device has shown says what may be queued, and what must be.
# usage: docs/testing/session-walk/run.sh <game> [--people 2|3|4|5] [--devices 1|2] [--games N] [--seed S] [+old +lose +crash +wipe | --no-trouble] [-v]
#   +old    Messages hands back the message that was tapped before       +lose   some moves never leave the device
#   +crash  the extension is killed without a chance to save             +wipe   a device loses its saved records
# All four are on unless some are named. See docs/testing/README.md.
set -e
HERE="${0:A:h}"; REPO="$HERE/../../.."; EXT="$REPO/DeckedOut MessagesExtension"
game="${1:-}"; [[ $# -gt 0 ]] && shift
typeset -A dirs; dirs=(cribbage Cribbage spades Spades hearts Hearts euchre Euchre idiot Idiot scopa Scopa whot Whot yaniv Yaniv)
dir="${dirs[$game]:-}"
[[ -n "$dir" ]] || { echo "usage: run.sh <cribbage|spades|hearts|euchre|idiot|scopa|whot|yaniv> [options]"; exit 2; }
BUILD="$HERE/build/$game"; mkdir -p "$BUILD/src"
sources=("$EXT/Utility/CardDef.swift" "$EXT/Utility/GameProtocols.swift" "$EXT/Utility/TableSimPlayable.swift"
  "$EXT/Utility/SeatedTable.swift" "${BASEFILE:-$EXT/Utility/TableSession.swift}" "$EXT/Games/$dir/Logic/"*.swift
  "$HERE/../table-harness/src/Shims.swift" "$HERE"/src/*.swift "$0")
newest=$(stat -f %m "${sources[@]}" | sort -n | tail -1)
if [[ ! -x "$BUILD/walk" || $(stat -f %m "$BUILD/walk") -le $newest ]]; then
  # Every device needs a manager and a settings store of its own, so two lines of the copies differ from the app's.
  rm -rf "$BUILD/src"; mkdir -p "$BUILD/src"
  cp "$EXT/Games/$dir/Logic/"*.swift "$HERE"/src/*.swift "$BUILD/src/"
  manager="$BUILD/src/${dir}GameManager.swift"
  grep -q 'private init()' "$manager" || { echo "${dir}GameManager.swift has no \"private init()\" any more: session-walk can't make one manager per device"; exit 2; }
  sed -i '' 's/private init()/init()/' "$manager"
  grep -q 'static let standard = UserDefaults()' "$HERE/../table-harness/src/Shims.swift" || { echo "Shims.swift has changed: session-walk can't give each device its own settings"; exit 2; }
  sed -e 's/static let standard = UserDefaults()/static var stores: [Int: UserDefaults] = [:]\
    static var standard: UserDefaults { if let s = stores[Harness.identity] { return s }; let s = UserDefaults(); stores[Harness.identity] = s; return s }/' \
    "$HERE/../table-harness/src/Shims.swift" > "$BUILD/src/Shims.swift"
  print -r -- "typealias GameManager = ${dir}Manager
typealias GameTable = ${dir}Table
let harnessGameType = GameType.$game" > "$BUILD/src/Registry.swift"
  SDK="$(xcrun --sdk macosx --show-sdk-path)"
  nice -n 15 swiftc -O -D DEBUG -suppress-warnings -target arm64-apple-ios17.0-macabi -sdk "$SDK" \
    -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift" -L "$SDK/System/iOSSupport/usr/lib/swift" \
    "$EXT/Utility/CardDef.swift" "$EXT/Utility/GameProtocols.swift" "$EXT/Utility/TableSimPlayable.swift" \
    "$EXT/Utility/SeatedTable.swift" "${BASEFILE:-$EXT/Utility/TableSession.swift}" "$BUILD/src/"*.swift -o "$BUILD/walk.$$"
  mv -f "$BUILD/walk.$$" "$BUILD/walk"
fi
trouble=(+old +lose +crash +wipe)
for a in "$@"; do [[ "$a" == +* || "$a" == --no-trouble ]] && trouble=(); done
SWIFT_DETERMINISTIC_HASHING=1 nice -n 15 "$BUILD/walk" "$@" $trouble
