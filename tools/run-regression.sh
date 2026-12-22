#!/bin/bash
# Runs the automated 3-client regression test against the open Studio place.
# Usage: bash tools/run-regression.sh            (core checks: PM_Prototype)
#        bash tools/run-regression.sh --all     (also runs the visual overlay test PM_Overlay)
# Expected passing output: "PASS: 116 checks passed ..." in tools/mp-out.txt.
# Needs: Roblox Studio open on PixelMystery.rbxl with the Studio MCP server on.
# Deploy local src/ first with: node tools/deploy.mjs
cd "$(dirname "$0")/.." || exit 1
ALL=0
[ "$1" = "--all" ] && ALL=1

echo "== PM_Prototype (3 clients, ~3-5 min)"
node tools/luau.mjs tools/run-multiplayer-test.luau Edit 380 > tools/mp-out.txt 2>&1
tail -c 1200 tools/mp-out.txt | tr '\r' '\n' | tail -5
if grep -q "PASS:" tools/mp-out.txt; then
  echo "RESULT PM_Prototype: PASS"
else
  echo "RESULT PM_Prototype: FAIL (see tools/mp-out.txt)"
  exit 1
fi

if [ "$ALL" = "1" ]; then
  echo "== PM_Overlay (3 clients, visual overlay test, ~2-4 min)"
  echo "   Tip: run 'bash tools/capture-watch.sh 190' in another terminal to save screenshots."
  node tools/luau.mjs tools/run-multiplayer-overlay.luau Edit 230 > tools/overlay-out.txt 2>&1
  tail -c 1200 tools/overlay-out.txt | tr '\r' '\n' | tail -5
  if grep -q "PASS:" tools/overlay-out.txt; then
    echo "RESULT PM_Overlay: PASS"
  else
    echo "RESULT PM_Overlay: FAIL (see tools/overlay-out.txt)"
    exit 1
  fi
fi
echo "RESULT: OK"
