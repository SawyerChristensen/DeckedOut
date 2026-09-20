#!/bin/zsh
# Compiles CardDef + HeartsEngine from the app with tests/*.swift (tests/main.swift is the entry point) and runs it.
# usage: docs/hearts/tools/engine-harness/run.sh [--games N]   (N = fuzz games, default 2000)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Games/Hearts/Logic/HeartsEngine.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
