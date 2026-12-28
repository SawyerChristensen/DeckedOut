#!/bin/zsh
# Checks what the real IdiotManager does with input that is picked but not yet played (raised cards, an armed
# Pick up, a swap being arranged) when the game moves on underneath it: a message arriving for the game on
# screen after the same player moved on another device, and a collapse and expand. The table harness has one
# device per player at a time, so it never gets there. Built like the table harness: the manager's own sources
# with that harness's stand-ins for sound, haptics and settings.
# usage: docs/idiot/tools/input-probe/run.sh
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
