#!/bin/zsh
# Plays the player's own turn back on the real IdiotManager. As one seat it makes a move through the functions
# the views call, lets none, some, all but one or all of the steps still waiting be shown, closes (the process is
# gone, as it is on every send with VoiceOver on) and opens again: the same message, a later one, or the same
# message on another device of theirs. It prints what is queued and everything handed to VoiceOver, and checks
# that each step of the turn is shown once and only once, that a card of the player's own is told as theirs when
# it comes back from a payload and not when their tap has just played it, and that the result is given once.
# Built like the table harness: the manager's own sources with that harness's stand-ins for sound and settings.
# usage: docs/idiot/tools/playback-probe/run.sh
set -e
HERE="${0:A:h}"
REPO="${HERE}/../../../.."
EXT="$REPO/DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
nice -n 15 swiftc -Onone -D DEBUG -target arm64-apple-ios17.0-macabi -sdk "$SDK" \
  -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift" -L "$SDK/System/iOSSupport/usr/lib/swift" \
  "$EXT/Utility/CardDef.swift" "$EXT/Utility/GameProtocols.swift" "$EXT/Utility/TableSimPlayable.swift" \
  "$EXT/Utility/SeatedTable.swift" "$EXT/Utility/TableSession.swift" "$EXT/Games/Idiot/Logic/"*.swift \
  "$REPO/docs/testing/table-harness/src/Shims.swift" "$HERE/main.swift" -o "$BUILD/probe"
SWIFT_DETERMINISTIC_HASHING=1 "$BUILD/probe"
