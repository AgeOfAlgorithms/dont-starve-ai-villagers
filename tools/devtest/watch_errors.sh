#!/bin/sh
# Dev only: closes a test's own game the moment it shows an error (the user, 2026-11-21, of a run left sitting on the
# game's "not enough hard drive space" screen: "why can't you detect this on your own and close the program when this
# happens?"). sh tools/devtest/watch_errors.sh <the run's output folder> &   - beside tools/devtest/run.sh.
# Every 3 s: a LUA ERROR in the game's log of THIS run -> the DST the harness started (its PID, from run.txt; never DST
# by name: that could be the user's game) is closed and <out>/stopped.txt says why. Ends when the run does.
OUT="${1:?the run's output folder}"
LOG="$HOME/OneDrive/Documents/Klei/DoNotStarveTogether/client_log.txt"
i=0
while [ $i -lt 200000 ]; do
    i=$((i + 1))
    sleep 3
    grep -aq "^output: " "$OUT/run.txt" 2>/dev/null && exit 0
    # (the harness deletes the last run's log before it starts the game: nothing is read before that)
    P=$(sed -n 's/.*DST started, pid \([0-9]*\).*/\1/p' "$OUT/run.txt" 2>/dev/null | tail -1)
    [ -z "$P" ] && continue
    if grep -aq "LUA ERROR" "$LOG" 2>/dev/null; then
        {
            echo "STOPPED: the game showed an error $((i * 3)) s into the run; its DST (pid $P) was closed."
            grep -a -B2 -A6 "LUA ERROR" "$LOG" | head -30
        } > "$OUT/stopped.txt"
        cp "$LOG" "$OUT/client_log_error.txt" 2>/dev/null
        taskkill //PID "$P" //F >/dev/null 2>&1
        exit 1
    fi
done
