#!/bin/zsh
# Type-checks the whole Messages extension without building it: no derived data, no asset catalog, no
# simulator, so it is quick and several can run at once. It finds everything the compiler would refuse.
#
#   docs/testing/typecheck.sh                 every error, then a one-line summary
#   docs/testing/typecheck.sh Hearts          only the diagnostics under a path containing "Hearts"
#   docs/testing/typecheck.sh --release       the same without DEBUG, as the App Store build compiles it:
#                                             the table tester and every `#if DEBUG` block are absent
#   docs/testing/typecheck.sh --release Hearts
#
# It checks a copy of the sources taken when it starts, so a file saved while it runs can neither stop it
# nor be half-read. The whole module goes through one compiler process (-wmo), about three times less work than
# one for each file, and errors in one file don't keep it from the others, so "0 errors under Hearts" means
# Hearts was compiled (tried with errors planted in three files, one of which doesn't even parse).
#
# The full build is still the last word (xcodebuild also compiles the asset catalog and links):
#   xcodebuild -project DeckedOut.xcodeproj -scheme "DeckedOut MessagesExtension" -configuration Debug \
#     -destination 'generic/platform=iOS Simulator' build
set -u
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
EXT="$REPO/DeckedOut MessagesExtension"
SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
DEFINES=(-D DEBUG)
LABEL="typecheck"
if [ "${1:-}" = "--release" ]; then
  DEFINES=()
  LABEL="typecheck (release)"
  shift
fi
FILTER="${1:-}"
OUT="$(mktemp -t deckedout-typecheck)"
COPY="$(mktemp -d -t deckedout-typecheck-src)"
trap 'rm -rf "$COPY" "$OUT"' EXIT
(cd "$EXT" && find . -name '*.swift' -print0 | rsync -a --from0 --files-from=- . "$COPY/")
FILES=$(find "$COPY" -name '*.swift' | wc -l | tr -d ' ')
if [ "$FILES" -eq 0 ]; then
  echo "$LABEL: could not copy the sources to $COPY; nothing was compiled"
  exit 2
fi
# Xcode writes the asset catalog's symbols (Image(.name)) into a file of its own; use the newest one a build left, if any.
SYMBOLS="$(find "$REPO/build" "$HOME/Library/Developer/Xcode/DerivedData" -name GeneratedAssetSymbols.swift -path '*MessagesExtension*' -print 2>/dev/null | head -1)"
find "$COPY" -name '*.swift' -print0 | xargs -0 nice -n 15 xcrun swiftc -typecheck -wmo $DEFINES -sdk "$SDK" -target arm64-apple-ios17.0-simulator \
  -continue-building-after-errors -module-name DeckedOut_MessagesExtension -swift-version 5 ${SYMBOLS:+"$SYMBOLS"} > "$OUT" 2>&1
STATUS=$?
# Diagnostics name the copy: point them back at the real files.
sed -i '' "s#$COPY/\./#$EXT/#g; s#$COPY/#$EXT/#g" "$OUT"
if grep -q "was modified during the build" "$OUT"; then
  echo "$LABEL: a source file changed while it was being compiled; nothing can be concluded, run it again"
  exit 2
fi
if [ -n "$FILTER" ]; then
  grep -E "(error|warning):" "$OUT" | grep -F "$FILTER" | sort -u
  ERRORS=$(grep -E "error:" "$OUT" | grep -cF "$FILTER")
  OTHERS=$(grep -E "error:" "$OUT" | grep -vcF "$FILTER")
  echo "$LABEL: $ERRORS error(s) under \"$FILTER\", $OTHERS elsewhere ($FILES files)"
  [ "$ERRORS" -eq 0 ]
else
  grep -E "^/.*error:" "$OUT" | sort -u
  echo "$LABEL: $(grep -E '^/.*error:' "$OUT" | sort -u | wc -l | tr -d ' ') error(s) (swiftc exit $STATUS, $FILES files)"
  [ "$STATUS" -eq 0 ]
fi
