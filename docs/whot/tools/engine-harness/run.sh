#!/bin/zsh
# Compiles WhotCardDef + WhotEngine + WhotGameState from the app with tests/*.swift (tests/main.swift is the entry
# point) and runs it. Also pulls in the real Utility/CardDef.swift since WhotGameState.swift's V2GameState
# conformance is typed against the shared `Card` (SPEC §3.1) even though Whot's own deck never uses it.
# usage: docs/whot/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count 2-5, default 500)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Games/Whot/Logic/WhotCardDef.swift" "$EXT/Games/Whot/Logic/WhotEngine.swift" "$EXT/Games/Whot/Logic/WhotGameState.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
