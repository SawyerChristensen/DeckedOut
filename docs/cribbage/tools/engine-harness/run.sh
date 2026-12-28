#!/bin/zsh
# Compiles CardDef + SeatedTable (the shared payload) + CribbageScorer + CribbageEngine + CribbageGameState from the app
# with tests/*.swift (tests/main.swift is the entry point) and runs it.
# usage: docs/cribbage/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count, default 2000)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Utility/SeatedTable.swift" "$EXT/Games/Cribbage/Logic/CribbageScorer.swift" "$EXT/Games/Cribbage/Logic/CribbageEngine.swift" "$EXT/Games/Cribbage/Logic/CribbageGameState.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
