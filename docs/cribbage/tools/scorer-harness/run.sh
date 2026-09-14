#!/bin/zsh
# Verified CribbageScorer suite (77 hand-worked cases; --fuzz-play and --exhaustive modes). usage: run.sh [--fuzz-play|--exhaustive]
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
swiftc -O "$EXT/Utility/CardDef.swift" "$EXT/Games/Cribbage/Logic/CribbageScorer.swift" "$HERE/main.swift" -o "$BUILD/harness"
"$BUILD/harness" "$@"
