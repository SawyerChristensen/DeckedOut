#!/bin/zsh
# Compiles WhotCardDef + WhotEngine from the app with tests/*.swift (tests/main.swift is the entry point) and runs it.
# SeatedTable + WhotGameState come along (both Foundation-only) so the payload and its `isWellFormed` are tested too.
# usage: docs/whot/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count 2-5 and style, default 500)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/SeatedTable.swift" "$EXT/Games/Whot/Logic/WhotCardDef.swift" "$EXT/Games/Whot/Logic/WhotEngine.swift" \
  "$EXT/Games/Whot/Logic/WhotGameState.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
