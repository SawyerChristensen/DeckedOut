#!/bin/zsh
# Compiles CardDef + IdiotEngine + IdiotGameState from the app with tests/*.swift (tests/main.swift is the entry point) and runs it.
# usage: docs/idiot/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count (2-5) and per style, default 500)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Games/Idiot/Logic/IdiotEngine.swift" "$EXT/Games/Idiot/Logic/IdiotGameState.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
