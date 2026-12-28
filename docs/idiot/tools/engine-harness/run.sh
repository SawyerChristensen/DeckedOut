#!/bin/zsh
# Compiles CardDef + IdiotEngine from the app with tests/*.swift (tests/main.swift is the entry point) and runs it.
# SeatedTable + IdiotGameState + IdiotSwap come along (all Foundation-only) so the payload, its `isWellFormed` and the
# swap turn's arithmetic are tested too.
# usage: docs/idiot/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count (2-5) and per style, default 500)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Utility/SeatedTable.swift" "$EXT/Games/Idiot/Logic/IdiotEngine.swift" \
  "$EXT/Games/Idiot/Logic/IdiotGameState.swift" "$EXT/Games/Idiot/Logic/IdiotSwap.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
