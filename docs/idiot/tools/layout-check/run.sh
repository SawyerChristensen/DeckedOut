#!/bin/zsh
# Runs the Idiot table's height budget (the app's own UI/IdiotTableLayout.swift, which needs nothing but
# CoreGraphics) over phones, seat counts and text sizes: whatever scale it picks, the page it adds up fits, and
# its sum agrees with the views' sizes written out again in main.swift. It checks the arithmetic, not the
# rendering: a view whose size changes has to change in IdiotTableLayout and in main.swift's sum too.
# usage: docs/idiot/tools/layout-check/run.sh
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
BUILD="$HERE/build"; mkdir -p "$BUILD"
nice -n 15 swiftc -O "$EXT/Games/Idiot/UI/IdiotTableLayout.swift" "$HERE/main.swift" -o "$BUILD/check"
"$BUILD/check"
