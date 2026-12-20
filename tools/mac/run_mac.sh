#!/bin/bash
# Build the GMSkelPlayer demo with Igor on macOS and run it, by default its unattended autotest.
#   bash tools/mac/run_mac.sh [seconds=240] [autotest|speed|shots] [folder of GMSkelPlayer.yyp]
# Needs GameMaker's runtime in /Users/Shared/GameMakerStudio2/Cache/runtimes and someone logged in at the Mac (the game opens
# a window: it is started through `open`, as a GUI app started straight from SSH crashes).
# Output (Igor log, runner log, autotest log + screenshots) in /tmp/gmskelplayer_mac/out.
set -u
SECS="${1:-240}"; AUTOTEST="${2:-autotest}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
PROJECT="${3:-$REPO/source/GMSkelPlayer_gml}"
WORK=/tmp/gmskelplayer_mac; COPY="$WORK/project"; OUT="$WORK/out"
rm -rf "$WORK/cache" "$WORK/temp" "$WORK/bin" "$OUT"; mkdir -p "$COPY" "$OUT" "$WORK/bin"

RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1)
IGOR="$RT/bin/igor/osx/arm64/Igor"
UF=$(dirname "$(ls -t "$HOME/Library/Application Support/GameMakerStudio2"/*/licence.plist | head -1)")
rsync -a --delete "$PROJECT/" "$COPY/"
echo "building the demo with $(basename "$RT") ..."
( cd "$WORK" && "$IGOR" -j=4 "--project=$COPY/GMSkelPlayer.yyp" --config=Default "--rp=$RT" "--uf=$UF" "--cache=$WORK/cache" \
  "--temp=$WORK/temp" "--of=$WORK/bin/game.ios" "--tf=$WORK/bin/game.zip" -r=VM -- mac PackageZip ) > "$OUT/igor.log" 2>&1
if [ ! -f "$WORK/bin/game.zip" ] && [ ! -f "$WORK/bin/assets/game.ios" ]; then echo "COMPILE FAILED"; grep -iE "error" "$OUT/igor.log" | head -30; tail -20 "$OUT/igor.log"; exit 1; fi
# Igor carries on after an error in the code
if grep -q "Fatal Error while compiling" "$OUT/igor.log"; then echo "COMPILE FAILED"; grep "^Error :\|Error : gml" "$OUT/igor.log" | head; exit 1; fi
echo "build ok"
# Igor's .app step stops at code signing over SSH (locked keychain). Run the way the IDE does: the YoYo Runner with
# -game on the built assets (game.ios).
if [ -f "$WORK/bin/game.zip" ]; then ( cd "$WORK/bin" && rm -rf zipx && mkdir zipx && cd zipx && unzip -q ../game.zip ); GAME="$WORK/bin/zipx/assets"; else GAME="$WORK/bin/assets"; fi
xattr -cr "$GAME"
RUNNER_APP="$RT/mac/YoYo Runner.app"
SAVE="$HOME/Library/Application Support/com.yoyogames.macyoyorunner"
rm -f "$SAVE"/skelplayer_* 2>/dev/null
pkill -f "game $GAME/game.ios" 2>/dev/null; sleep 1
echo "running for up to ${SECS}s (autotest=$AUTOTEST) ..."
open -n -W -a "$RUNNER_APP" --env "SKELPLAYER_RUN=$AUTOTEST" --stdout "$OUT/runner.log" --stderr "$OUT/runner.log" \
  --args -game "$GAME/game.ios" $([ "$AUTOTEST" = autotest ] && echo -autotest) &
OPENPID=$!
T=0
while kill -0 $OPENPID 2>/dev/null && [ $T -lt "$SECS" ]; do sleep 1; T=$((T + 1)); done
if kill -0 $OPENPID 2>/dev/null; then echo "TIMEOUT after ${SECS}s: killing"; screencapture -x "$OUT/timeout_screen.png" 2>/dev/null; pkill -f "game $GAME/game.ios"; fi
wait $OPENPID 2>/dev/null
cp "$SAVE"/skelplayer_* "$OUT/" 2>/dev/null
LATEST_CRASH=$(ls -t "$HOME/Library/Logs/DiagnosticReports/"Mac_Runner* 2>/dev/null | head -1)
if [ -n "$LATEST_CRASH" ] && [ "$(find "$LATEST_CRASH" -newer "$OUT/igor.log" 2>/dev/null)" ]; then echo "CRASH REPORT: $LATEST_CRASH"; cp "$LATEST_CRASH" "$OUT/"; fi
echo "---- runner log (filtered)"; grep -iE "GMSkelPlayer|error|fail|dylib|exception|unhandled" "$OUT/runner.log" | grep -v "autotest\] PASS" | head -60
echo "---- autotest log"; cat "$OUT/skelplayer_log.txt" 2>/dev/null || echo "(none)"
echo "---- out: $OUT"
