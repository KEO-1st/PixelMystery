#!/bin/bash
# Live input check helper (run during a Play session).
# 1) teleports the other player next to the local player (clear line of sight)
# 2) finds that player on the local screen
# 3) sends a real mouse click there
# 4) prints the HUD/feedback and saves a screenshot.
# Usage: bash tools/live-click.sh [screenshotName] [aimOffsetY]
cd "$(dirname "$0")/.." || exit 1
NAME=${1:-live-click}
OFFSET=${2:-1}
echo "== teleport bot near local player"
node tools/luau.mjs tools/live-teleport.luau Server 25 2>&1 | head -2
echo "== find bot on screen"
OUT=$(node tools/luau.mjs tools/probe-client.luau Client 25 2>&1 | head -1)
echo "$OUT"
XY=$(echo "$OUT" | sed -n 's/.*targetScreen=(\([0-9]*\),\([0-9]*\)).*/\1 \2/p')
X=$(echo $XY | cut -d' ' -f1)
Y=$(echo $XY | cut -d' ' -f2)
if [ -z "$X" ] || [ -z "$Y" ]; then echo "no screen position"; exit 1; fi
echo "== click at $X,$Y"
node tools/studio.mjs user_mouse_input "{\"datamodel_type\":\"Client\",\"actions\":[{\"action\":\"moveTo\",\"x\":$X,\"y\":$Y},{\"action\":\"wait\",\"wait_time_ms\":150},{\"action\":\"mouseButtonClick\",\"mouse_button\":\"left\"},{\"action\":\"wait\",\"wait_time_ms\":500}]}" 2>&1 | head -2
echo "== hud"
node tools/luau.mjs tools/client-read.luau Client 25 2>&1 | head -9
echo "== screenshot"
node tools/capture.mjs "$NAME" Client 2>&1 | head -2
