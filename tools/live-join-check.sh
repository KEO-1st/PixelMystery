#!/bin/bash
# Live mid-round join check (run during a PM_LiveJoin Play session).
# Waits for round 1 (solo real player), adds the bot mid-round, then watches
# round 2 (bot = Sheriff) and prints the HUD and the server-side player state.
cd "$(dirname "$0")/.." || exit 1
echo "== wait for round 1"
for i in $(seq 1 25); do
  OUT=$(node tools/luau.mjs tools/client-read.luau Client 15 2>&1 | tr '\n' ' ')
  ST=$(echo "$OUT" | sed -n 's/.*StateLabel=\([^|]*\)|.*/\1/p')
  echo "$(date +%H:%M:%S) state=$ST"
  if [ "$ST" = "ROUND 1" ]; then break; fi
  sleep 1
done
echo "== round 1 hud (real player solo)"
node tools/luau.mjs tools/client-read.luau Client 25 2>&1 | sed -n '2,7p'
echo "== create bot MID-ROUND"
node tools/luau.mjs tools/live-create-bot.luau Server 25 2>&1 | head -4
echo "== hud right after the mid-round join"
node tools/luau.mjs tools/client-read.luau Client 25 2>&1 | sed -n '5,6p'
echo "== server state right after the mid-round join"
node tools/luau.mjs tools/live-create-bot.luau Server 25 2>&1 | head -4
echo "== wait for round 2"
for i in $(seq 1 40); do
  OUT=$(node tools/luau.mjs tools/client-read.luau Client 15 2>&1 | tr '\n' ' ')
  ST=$(echo "$OUT" | sed -n 's/.*StateLabel=\([^|]*\)|.*/\1/p')
  echo "$(date +%H:%M:%S) state=$ST"
  if [ "$ST" = "ROUND 2" ]; then break; fi
  sleep 2
done
echo "== round 2 hud"
node tools/luau.mjs tools/client-read.luau Client 25 2>&1 | sed -n '5,6p'
echo "== round 2 server state"
node tools/luau.mjs tools/live-create-bot.luau Server 25 2>&1 | head -4
