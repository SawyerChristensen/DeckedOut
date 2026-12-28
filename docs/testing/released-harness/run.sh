#!/bin/zsh
# Plays whole games of Gin Rummy, Crazy 8s and Golf through their real managers on the Mac, each person with a device of
# their own, and runs one check per fix of docs/audit/released-games.md. See ../README.md.
# usage: docs/testing/released-harness/run.sh [--old <git ref>] <checks|gin|crazy8s|golf> [--with new|old|mixed] [--games N] [--players 2,3,4] [--seed S] [--verbose]
set -e
HERE="${0:A:h}"
REPO="$HERE/../../.."
EXT="DeckedOut MessagesExtension"
OLD=main # the managers that are in people's hands
if [[ "$1" == "--old" ]]; then OLD="$2"; shift 2; fi
BUILD="$HERE/build"; mkdir -p "$BUILD"
files=("Games/Gin/Logic/GinGameManager.swift" "Games/Crazy 8s/Logic/Crazy8sManager.swift" "Games/Golf/Logic/GolfGameManager.swift")
view="Games/Crazy 8s/UI/Crazy8sGameView.swift"
TMP="$(mktemp -d -t released-harness)"; trap 'rm -rf "$TMP"' EXIT

# A manager is a singleton that waits on real time and reads the device's own settings. The copy that is compiled can be made
# once per device, waits on the harness's clock, and has its device's settings. Nothing else in it is changed.
adapt() {
  perl -pe '
    s/^import Foundation$/import Foundation\nimport Combine/;
    s/\bprivate init\(\) \{\}/init() {}/;
    s/^(\s*static let shared = \w+\(\).*)$/$1\n    let harness = DeviceServices()/;
    s/\bTask\.sleep\(/Clock.sleep(/g;
    s/\bTask \{ \@MainActor in/Clock.task {/g;
    s/\bTask \{ \@MainActor (\[weak self\]) in/Clock.task { $1 in/g;
    s/\bUserDefaults\.standard\b/harness.defaults/g;
    s/\bWinTracker\.shared\b/harness.wins/g;
    s/\bCurrentTheme\.shared\b/harness.theme/g;
    s/\bUIAccessibility\.isReduceMotionEnabled\b/harness.reducesMotion/g;
    s/\.shuffled\(\)/.shuffled(using: &DiceBox.shared)/g;'
}
# Crazy 8s decides in its view when an opponent's turn has been shown, so that function is taken from the view as it is.
replay() {
  print "struct Crazy8sReplay {\n    let game: Crazy8sManager\n    let motionSpeed: Double\n    @MainActor"
  sed -n '/private func animateOpponentsTurn() async {/,/^    }$/p' | sed 's/private func animateOpponentsTurn/func animateOpponentsTurn/; s/Task\.sleep(/Clock.sleep(/g'
  print "}"
}
# The released managers are compiled beside today's, under other names. What passes between them is only ever the payload.
rename_old() { perl -pe 's/\b(Crazy8s(?:Manager|Variant|TurnAction|LegacyGameState|V2GameState|Replay)|Golf(?:Manager|GameState|V2GameState|MidTurnStash)|Gin(?:RummyManager|RummyGameState|RummyV2GameState|RoundWinType|RoundWinner))\b/Old$1/g'; }

for f in $files; do
  adapt < "$REPO/$EXT/$f" > "$TMP/New${f:t}"
  git -C "$REPO" show "$OLD:$EXT/$f" | adapt | rename_old > "$TMP/Old${f:t}"
done
replay < "$REPO/$EXT/$view" > "$TMP/NewReplay.swift"
git -C "$REPO" show "$OLD:$EXT/$view" | replay | rename_old > "$TMP/OldReplay.swift"
cp "$HERE/src/Adapters.swift" "$TMP/NewAdapters.swift"
rename_old < "$HERE/src/Adapters.swift" > "$TMP/OldAdapters.swift"
perl -pe 's{cards\.shuffle\(\)}{cards.shuffle(using: &DiceBox.shared)}' "$REPO/$EXT/Utility/CardDef.swift" > "$TMP/CardDef.swift"
cp "$REPO/$EXT/Utility/GameProtocols.swift" "$REPO/$EXT/Games/Gin/Logic/MeldValidator.swift" "$TMP/"
adapt < "$REPO/$EXT/Utility/TurnQueue.swift" > "$TMP/TurnQueue.swift"
for f in "$HERE"/src/*.swift; do [[ "${f:t}" == Adapters.swift ]] || cp "$f" "$TMP/"; done

# Compiled only when something it is made of has changed.
key="$(cat "$TMP"/*.swift | shasum | cut -d' ' -f1)"
if [[ ! -x "$BUILD/harness-$key" ]]; then
  rm -f "$BUILD"/harness-*(N)
  SDK="$(xcrun --sdk macosx --show-sdk-path)"
  swiftc -O -swift-version 5 -parse-as-library -suppress-warnings -target arm64-apple-ios17.0-macabi -sdk "$SDK" \
    -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" -I "$SDK/System/iOSSupport/usr/lib/swift" -L "$SDK/System/iOSSupport/usr/lib/swift" \
    "$TMP"/*.swift -o "$BUILD/harness-$key.$$"
  mv -f "$BUILD/harness-$key.$$" "$BUILD/harness-$key"
fi
export SWIFT_DETERMINISTIC_HASHING=1
# Whole games are played by one process for each number of players, side by side, up to half the machine's cores.
sizes=(2 3 4 5 6); [[ -n "${@[(re)--players]}" ]] && sizes=(${(s:,:)@[$(( ${@[(ie)--players]} + 1 ))]})
if [[ "$1" == checks || ${#sizes} == 1 ]]; then exec "$BUILD/harness-$key" "$@"; fi
at_once=$(( $(sysctl -n hw.ncpu) / 2 )); (( at_once < 1 )) && at_once=1
[[ -n "${@[(re)--players]}" ]] && { at=${@[(ie)--players]}; argv=("${@[1,at-1]}" "${@[at+2,-1]}"); }
print -l $sizes | xargs -P $at_once -I{} sh -c '"$@" > "$0/{}.out" 2>&1 || touch "$0/failed"' "$TMP" "$BUILD/harness-$key" "$@" --players {}
for size in $sizes; do cat "$TMP/$size.out"; done
[[ ! -e "$TMP/failed" ]]
