#!/bin/bash
# Builds the GMSkelPlayer demo app for the iOS simulator, without signing: proves that the game builds with Xcode.
#     [RUN=autotest] [REF=folder] [DEVICE=1] bash tools/mac/ios_build.sh [work folder]
# RUN=autotest makes the app that tests itself; tools/mac/ios_sim.sh runs it.
# DEVICE=1 also links the app for real iPhones (arm64, not signed, so it can't be installed).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="${1:-/tmp/gmskelplayer_ios}"
export PATH="$HOME/tools/bin:$PATH"
RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1)
IGOR="$RT/bin/igor/osx/arm64/Igor"
UF=$(dirname "$(ls -t "$HOME/Library/Application Support/GameMakerStudio2"/*/licence.plist | head -1)")
OUT="$WORK/out"
rm -rf "$WORK"; mkdir -p "$WORK/proj" "$OUT"

echo "== igor ($(basename "$RT"))"
# build a copy of the project, never the repo folder (Igor writes beside it)
cp -R "$ROOT/source/GMSkelPlayer_gml/." "$WORK/proj/"
[ -n "${REF:-}" ] && mkdir -p "$WORK/proj/datafiles/ref" && cp "$REF"/* "$WORK/proj/datafiles/ref/"   # more reference files
[ -n "${RUN:-}" ] && printf '%s' "$RUN" > "$WORK/proj/datafiles/skelplayer_run.txt"
perl "$ROOT/tools/mac/register_files.pl" "$WORK/proj/GMSkelPlayer.yyp" "$WORK/proj/datafiles" || exit 1
(cd "$WORK" && "$IGOR" -j=4 "--project=$WORK/proj/GMSkelPlayer.yyp" --config=Default "--rp=$RT" "--uf=$UF" \
    "--cache=$WORK/cache" "--temp=$WORK/temp" "--of=$WORK/bin/game.ios" "--tf=$WORK/bin/GMSkelPlayer.ipa" -r=VM -- ios Package \
    > "$OUT/igor.log" 2>&1)
XP="$WORK/bin/GMSkelPlayer"
[ -d "$XP/GMSkelPlayer.xcodeproj" ] || { echo "IGOR MADE NO XCODE PROJECT"; grep -iE "error" "$OUT/igor.log" | head -20; exit 1; }
echo "== xcodebuild (simulator, no signing)"
# Xcode 27 builds the simulator from iOS 15; the game's own minimum (options_ios) is 15.0 too
(cd "$XP" && xcodebuild -project GMSkelPlayer.xcodeproj -scheme GMSkelPlayer -configuration Release -sdk iphonesimulator \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO \
    IPHONEOS_DEPLOYMENT_TARGET=15.0 build > "$OUT/xcodebuild.log" 2>&1)
APP="$WORK/dd/Build/Products/Release-iphonesimulator/GMSkelPlayer.app"
if ! grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild.log"; then
    echo "XCODEBUILD FAILED"; grep -E "error:|Undefined symbols|referenced from" "$OUT/xcodebuild.log" | sort -u | head -30; exit 1
fi
# Igor carries on after an error in the code
if grep -q "Fatal Error while compiling" "$OUT/igor.log"; then echo "COMPILE FAILED"; grep "^Error :\|Error : gml" "$OUT/igor.log" | head; exit 1; fi
echo "build ok"

echo "app: $APP"
lipo -info "$APP/GMSkelPlayer"
echo "output: $OUT"
if [ -n "${DEVICE:-}" ]; then
    echo "== xcodebuild (device, no signing)"
    (cd "$XP" && xcodebuild -project GMSkelPlayer.xcodeproj -scheme GMSkelPlayer -configuration Release -sdk iphoneos \
        -destination "generic/platform=iOS" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO \
        IPHONEOS_DEPLOYMENT_TARGET=15.0 build > "$OUT/xcodebuild_device.log" 2>&1)
    grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild_device.log" || { echo "DEVICE BUILD FAILED"; grep -E "error:|Undefined symbols|referenced from" "$OUT/xcodebuild_device.log" | sort -u | head -30; exit 1; }
    BIN="$WORK/dd/Build/Products/Release-iphoneos/GMSkelPlayer.app/GMSkelPlayer"
    lipo -info "$BIN"; xcrun vtool -show-build "$BIN" | grep -E "platform|minos"
fi
