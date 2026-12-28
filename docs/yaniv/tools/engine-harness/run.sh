#!/bin/zsh
# Compiles CardDef + YanivCardDef + YanivEngine from the app with tests/*.swift (tests/main.swift is the entry point)
# and runs it. SeatedTable + YanivGameState come along (both Foundation-only) so the payload and its `isWellFormed`
# are tested too.
# usage: docs/yaniv/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count (2-5) and per style, default 500)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Utility/SeatedTable.swift" "$EXT/Games/Yaniv/Logic/YanivCardDef.swift" \
  "$EXT/Games/Yaniv/Logic/YanivEngine.swift" "$EXT/Games/Yaniv/Logic/YanivGameState.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
