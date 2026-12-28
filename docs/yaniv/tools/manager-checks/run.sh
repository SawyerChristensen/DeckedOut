#!/bin/zsh
# Focused checks of the real YanivManager, off the simulator: what a player or a bubble is shown and told at the
# moments the two harnesses don't look at (they play whole games, and judge them by how they end).
# Builds the shared session base and Yaniv's Logic folder with the table harness's stand-ins and tests/*.swift.
# usage: docs/yaniv/tools/manager-checks/run.sh
set -e
HERE="${0:A:h}"
EXT="${HERE}/../../../../DeckedOut MessagesExtension"
SHIMS="${HERE}/../../../testing/table-harness/src/Shims.swift"
BUILD="$HERE/build"; mkdir -p "$BUILD"
# Built for Mac Catalyst, like the table harness, so the manager's own "import UIKit" resolves and the binary runs on the Mac.
SDK="$(xcrun --sdk macosx --show-sdk-path)"
nice -n 15 swiftc -O -D DEBUG -target arm64-apple-ios17.0-macabi -sdk "$SDK" \
  -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift" -L "$SDK/System/iOSSupport/usr/lib/swift" \
  "$EXT/Utility/CardDef.swift" "$EXT/Utility/GameProtocols.swift" "$EXT/Utility/TableSimPlayable.swift" \
  "$EXT/Utility/SeatedTable.swift" "$EXT/Utility/TableSession.swift" "$EXT/Games/Yaniv/Logic/"*.swift \
  "$SHIMS" "$HERE"/tests/*.swift -o "$BUILD/checks.$$"
mv -f "$BUILD/checks.$$" "$BUILD/checks"
"$BUILD/checks" "$@"
