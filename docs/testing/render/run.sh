#!/bin/zsh
# Draws one card game's real views on the Mac, with no simulator: plays seeded games through the real manager and
# saves a picture of each screen worth looking at, then all of them on one contact sheet. See README.md.
# usage: docs/testing/render/run.sh <cribbage|spades|hearts|euchre|idiot|scopa|whot|yaniv|notice|all> [--width 375] [--lang en,de,ar]
#        [--text default|largest] [--out DIR] [--only "results,your turn"] [--seed N] [--height 790] [--dark]
#        [--narrow | --sideways | --open | --folded] (an iPhone Duo's sheet, shut or open)
# IDIOT_VARIANT=vandtia deals Idiot by the Swedish rules, as in the other tools.
set -e
HERE="${0:A:h}"
EXT="${HERE:h:h:h}/DeckedOut MessagesExtension"
usage() { sed -n '4,6s/^# *//p' "$HERE/run.sh"; exit 2 }

game="$1"; shift || usage
width=375 height=790 langs=en text=default out="$HERE/build/pictures" only="" seed=1 dark=0 pose=
given=("$@")
while (( $# )); do
  case "$1" in
    --dark) dark=1; shift; continue ;;
    # What each leaves a table once it is scaled to fit (MessagesViewController.fit), clear of the safe areas.
    --narrow) pose=narrow width=441 height=726; shift; continue ;;
    --sideways) pose=sideways width=690 height=476; shift; continue ;;
    --open) pose=open width=594 height=741; shift; continue ;;
    --folded) pose=folded width=601 height=750; shift; continue ;;
    --width|--height|--lang|--text|--out|--only|--seed) (( $# > 1 )) || usage ;;
    *) echo "unknown option: $1"; usage ;;
  esac
  case "$1" in
    --width) width="$2" ;;
    --height) height="$2" ;;
    --lang) langs="$2" ;;
    --text) text="$2" ;;
    --out) out="${2:A}" ;;
    --only) only="$2" ;;
    --seed) seed="$2" ;;
  esac
  shift 2
done
[[ "$text" == default || "$text" == largest ]] || { echo "--text is default or largest"; exit 2 }

case "$game" in
  cribbage|spades|hearts|euchre|idiot|scopa|whot|yaniv) dir="${(C)game}" ;;
  notice) game=cribbage; dir=Cribbage; notice=1 ;; # the update notice, drawn by Cribbage's program
  all) # one after the other; a game that can't be drawn doesn't stop the rest
    failed=()
    for each in cribbage spades hearts euchre idiot scopa whot yaniv; do "$0" "$each" "${given[@]}" || failed+=("$each"); done
    (( $#failed == 0 )) || { echo "not drawn: $failed"; exit 1 }
    exit 0 ;;
  *) echo "unknown game: $game"; usage ;;
esac

name="$game" # of the pictures
[[ -n "$notice" ]] && name=notice
[[ "$game" == idiot && "$IDIOT_VARIANT" == vandtia ]] && name=vandtia
BUILD="$HERE/build"; APP="$BUILD/$game/Render.app/Contents"; RESOURCES="$BUILD/resources"
mkdir -p "$APP/MacOS" "$RESOURCES" "$BUILD/home" "$out"

# The art and the strings, compiled from the catalogs as they are now (shared by all the games).
stamp="$(cd "$EXT" && find Assets.xcassets -type f -print0 | xargs -0 stat -f '%N %m %z' | sort | shasum)"
if [[ ! -f "$RESOURCES/Assets.car" || "$(cat "$BUILD/assets.stamp" 2>/dev/null)" != "$stamp" ]]; then
  echo "compiling the asset catalog"
  # A Mac Catalyst app's catalog. The names it gives the art and the colours (Color.winYellow) are asked for first: asking for both at once writes only those.
  catalog=(nice -n 15 xcrun actool "$EXT/Assets.xcassets" --platform macosx --ui-framework-family uikit --minimum-deployment-target 15.0 --target-device mac --output-format human-readable-text --compile "$RESOURCES")
  "${catalog[@]}" --bundle-identifier local.render --generate-swift-asset-symbols "$BUILD/GeneratedAssetSymbols.swift" --generate-swift-asset-symbol-extensions YES > "$BUILD/assets.log" 2>&1 \
    && "${catalog[@]}" >> "$BUILD/assets.log" 2>&1 || { cat "$BUILD/assets.log"; echo "the asset catalog doesn't compile"; exit 1 }
  print -r -- "$stamp" > "$BUILD/assets.stamp"
fi
if ! cmp -s "$EXT/Localizable.xcstrings" "$BUILD/Localizable.xcstrings"; then
  cp "$EXT/Localizable.xcstrings" "$BUILD/Localizable.new.xcstrings"
  mkdir -p "$BUILD/strings"; mv "$BUILD/Localizable.new.xcstrings" "$BUILD/strings/Localizable.xcstrings"
  nice -n 15 xcrun xcstringstool compile "$BUILD/strings/Localizable.xcstrings" --output-directory "$RESOURCES" || { echo "the string catalog doesn't compile"; exit 1 }
  mv "$BUILD/strings/Localizable.xcstrings" "$BUILD/Localizable.xcstrings"
fi
rsync -a --delete "$EXT/Fonts/" "$RESOURCES/Fonts/"

# The game's sources and the shared ones, copied and changed where an off-screen picture needs it (prepare.py).
print -r -- "let pictures = ${dir}Pictures.self" > "$BUILD/$game/Registry.swift"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
# One process, at low priority. Mac Catalyst, so that UIKit is there and the result still runs on the Mac.
compile=(nice -n 15 swiftc -Onone -whole-module-optimization -D DEBUG -swift-version 5 -module-name Render -target arm64-apple-ios18.0-macabi -sdk "$sdk"
  -Fsystem "$sdk/System/iOSSupport/System/Library/Frameworks" -I "$sdk/System/iOSSupport/usr/lib/swift" -L "$sdk/System/iOSSupport/usr/lib/swift")
attempt=1
while true; do
  python3 "$HERE/prepare.py" "$dir" "$BUILD/$game/src"
  sources=("$BUILD/$game/src/"**/*.swift "$HERE"/src/*.swift "$HERE/src/games/$game.swift" "$BUILD/$game/Registry.swift" "$BUILD/GeneratedAssetSymbols.swift")
  stamp="$({ print -r -- "$compile"; shasum "${sources[@]}" } | shasum)"
  [[ -x "$APP/MacOS/render" && "$(cat "$BUILD/$game/stamp" 2>/dev/null)" == "$stamp" ]] && break
  echo "compiling $game"
  if "${compile[@]}" "${sources[@]}" -o "$BUILD/$game/render.new" > "$BUILD/$game/compile.log" 2>&1; then
    mv -f "$BUILD/$game/render.new" "$APP/MacOS/render"
    print -r -- "$stamp" > "$BUILD/$game/stamp"
    break
  fi
  # A file saved while it was being compiled? Then once more, with what is there now.
  python3 "$HERE/prepare.py" "$dir" "$BUILD/$game/src"
  if (( attempt++ < 5 )) && [[ "$({ print -r -- "$compile"; shasum "${sources[@]}" } | shasum)" != "$stamp" ]]; then echo "the sources changed meanwhile"; continue; fi
  grep "error:" "$BUILD/$game/compile.log" | sort -u | sed "s#$BUILD/$game/src/##" | head -40
  echo "$game doesn't compile (all of it: $BUILD/$game/compile.log)"
  exit 1
done
cat > "$APP/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.render.$game</string><key>CFBundleExecutable</key><string>render</string>
<key>CFBundleName</key><string>Render</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>en</string><key>LSUIElement</key><true/><key>LSBackgroundOnly</key><true/>
</dict></plist>
PLIST
ln -sfn "$RESOURCES" "$APP/Resources"

# A home folder of its own, so that nothing the system frameworks save on the way lands in the real one.
result=0
for lang in ${(s:,:)langs}; do
  rm -f "$BUILD/home/drawing"
  HOME="$BUILD/home" CFFIXED_USER_HOME="$BUILD/home" SWIFT_DETERMINISTIC_HASHING=1 \
  RENDER_GAME="$name" RENDER_OUT="$out" RENDER_LANG="$lang" RENDER_WIDTH="$width" RENDER_HEIGHT="$height" RENDER_TEXT="$text" RENDER_ONLY="$only" RENDER_SEED="$seed" RENDER_DARK="$dark" RENDER_POSE="$pose" \
    nice -n 15 "$APP/MacOS/render" -AppleLanguages "($lang)" -AppleLocale "${lang//-/_}" 2>&1 && continue
  result=1
  [[ -f "$BUILD/home/drawing" ]] && echo "$name stopped at \"$(<"$BUILD/home/drawing")\". The app would too, unless a stand-in is to blame."
done
exit $result
