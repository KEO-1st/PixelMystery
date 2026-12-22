#!/bin/bash
# Polls the PM_Stage test attribute and acts on marked stages: sends the focus
# signal, captures screenshots, reads the HUD. Reads the stage from whichever
# DataModel Studio reports as focused (execute_luau only works there).
# Usage: bash tools/capture-watch.sh [seconds]
cd "$(dirname "$0")/.." || exit 1
DURATION=${1:-180}
END=$((SECONDS + DURATION))
sent_focus=0
got_dead=0
got_result=0
got_kill=0
while [ $SECONDS -lt $END ]; do
  DM=$(node tools/studio.mjs get_studio_state '{}' 2>&1 | sed -n 's/.*Focused DataModel in the viewport: \([A-Za-z]*\).*/\1/p' | head -1 | tr -d '\r')
  TS=$(date +%H:%M:%S)
  if [ "$DM" != "Client" ] && [ "$DM" != "Server" ]; then
    echo "$TS focused=$DM (waiting for play)"
    sleep 2
    continue
  fi
  STAGE=$(node tools/luau.mjs tools/stage.luau "$DM" 15 2>&1 | head -1 | tr -d '\r')
  case "$STAGE" in
    need_focus)
      if [ $sent_focus -eq 0 ] && [ "$DM" = "Client" ]; then
        FOCUS=$(node tools/luau.mjs tools/send-focus.luau Client 15 2>&1 | head -1 | tr -d '\r')
        echo "$TS focus signal (via Client): $FOCUS"
        [[ "$FOCUS" == focus:* ]] && sent_focus=1
      else
        echo "$TS stage=$STAGE dm=$DM"
      fi
      ;;
    dead)
      if [ $got_dead -eq 0 ]; then
        sleep 1
        echo "$TS capture death-overlay"
        node tools/capture.mjs death-overlay Client 2>&1 | head -1
        node tools/luau.mjs tools/client-read.luau Client 15 2>&1 | head -8
        got_dead=1
      else
        echo "$TS stage=$STAGE dm=$DM"
      fi
      ;;
    result)
      if [ $got_result -eq 0 ]; then
        sleep 1
        echo "$TS capture innocents-banner"
        node tools/capture.mjs innocents-banner Client 2>&1 | head -1
        node tools/luau.mjs tools/client-read.luau Client 15 2>&1 | head -8
        got_result=1
      else
        echo "$TS stage=$STAGE dm=$DM"
      fi
      ;;
    killer_result)
      if [ $got_kill -eq 0 ]; then
        sleep 1
        echo "$TS capture killer-banner"
        node tools/capture.mjs killer-banner Client 2>&1 | head -1
        node tools/luau.mjs tools/client-read.luau Client 15 2>&1 | head -8
        got_kill=1
      else
        echo "$TS stage=$STAGE dm=$DM"
      fi
      ;;
    *)
      echo "$TS stage=$STAGE dm=$DM"
      ;;
  esac
  sleep 1
done
echo "capture watch finished"
