#!/bin/sh
# Dev only: one live run with the real model and its scorecard. sh tools/devtest/liverun.sh <out dir>
# (refuses while any DST runs; the client log is kept beside the run's output - the next run deletes the game's own)
OUT="${1:?an output folder}"
N=$(tasklist | grep -ic dontstarve)
if [ "$N" != "0" ]; then echo "GAME RUNNING: not started"; exit 3; fi
# (never a run with a file that does not parse: the game would sit on its error screen for the whole turn)
LJ=$HOME/miniconda3/envs/teardown/Library/bin/luajit.exe
# (SCENE=survive RUN_SECONDS=1080 MINUTES=20: the long run - tools/devtest/survive.lua, 16.5 minutes of play)
SCENE="${SCENE:-live}"
for f in scripts/aivillagers/*.lua scripts/components/*.lua scripts/prefabs/*.lua scripts/brains/*.lua scripts/stategraphs/*.lua modmain.lua modinfo.lua "tools/devtest/$SCENE.lua"; do
    "$LJ" -e "assert(loadfile('$f'))" || { echo "DOES NOT PARSE: $f - not started"; exit 4; }
done
mkdir -p "$OUT"
rm -f "$OUT/run.txt" "$OUT/stopped.txt"
( sh tools/devtest/watch_errors.sh "$OUT" > /dev/null 2>&1 & )
SPOKEN_AFTER="${SPOKEN_AFTER:-545}" SCENE_SRC="$SCENE" RUN_SECONDS="${RUN_SECONDS:-600}" LLM=real LLM_CAP_IN="${LLM_CAP_IN:-2600000}" LLM_CAP_OUT="${LLM_CAP_OUT:-120000}" \
    KOETAMA="$(pwd)/tools/devtest/koetama_limit.sh" \
    python ../../teardown-mods/tools/turn.py run --what "aivillagers live run ($SCENE)" --minutes "${MINUTES:-14}" -- sh tools/devtest/run.sh "$OUT" > "$OUT/run.txt" 2>&1
cp "$HOME/OneDrive/Documents/Klei/DoNotStarveTogether/client_log.txt" "$OUT/client_log.txt" 2>/dev/null
M="/c/Program Files (x86)/Steam/steamapps/common/Don't Starve Together/mods"
if [ "$(tasklist | grep -ic dontstarve)" = "0" ]; then rm -rf "$M/proxcomms" "$M/proxcomms_devtest"; fi
[ -f "$OUT/stopped.txt" ] && cat "$OUT/stopped.txt"
python tools/devtest/scorecard.py "$OUT/client_log.txt" > "$OUT/scorecard.txt" 2>&1
grep -o '"used": {[^}]*}' "$OUT/fake_llm.txt" 2>/dev/null | tail -1 >> "$OUT/scorecard.txt"; true | grep -o '"used": {[^}]*}' | tail -1 >> "$OUT/scorecard.txt"
cat "$OUT/scorecard.txt"
