#!/bin/zsh
# Compiles WhotCardDef + WhotEngine from the app with tests/*.swift (tests/main.swift is the entry point) and runs it.
# usage: docs/whot/tools/engine-harness/run.sh [--games N]   (N = fuzz games per player count 2-5, default 500)
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Games/Whot/Logic/WhotCardDef.swift" "$EXT/Games/Whot/Logic/WhotEngine.swift" "$HERE"/tests/*.swift -o "$BUILD/harness"
"$BUILD/harness" "$@"
