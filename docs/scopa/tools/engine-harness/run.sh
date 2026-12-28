#!/bin/zsh
# Compiles CardDef + ScopaEngine from the app with tests/*.swift (tests/main.swift is the entry point) and runs it.
# SeatedTable + ScopaGameState come along (both Foundation-only) so the payload and its `isWellFormed` are tested too.
# usage: docs/scopa/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count (2-4) and per style, default 500)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Utility/SeatedTable.swift" "$EXT/Games/Scopa/Logic/ScopaEngine.swift" \
  "$EXT/Games/Scopa/Logic/ScopaGameState.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
