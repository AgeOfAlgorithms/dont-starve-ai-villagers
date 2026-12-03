#!/bin/sh
# One automated in-game run (dev only): installs this mod, then runs Proximity Comms' dev harness (its repo next to
# this one, PROXCOMMS) with this folder's scene and its scripted model. Queue it through the teardown-mods broker:
#   python <teardown-mods>/tools/turn.py run --what "aivillagers: devtest" --minutes 8 -- sh tools/devtest/run.sh <scratch>
# SCENE_SRC=coop | night | live: another scene. LLM=real: the user's real model (tools/devtest/real_llm.py: capped).
# Run from the mod's folder (Git Bash): KOETAMA=<a koetama build> sh tools/devtest/run.sh <scratch dir>
OUT="${1:?a scratch folder}"
PROXCOMMS="${PROXCOMMS:-$(cd .. && pwd)/proxcomms}"
HERE="$(pwd)"
sh tools/install.sh
# (SCENE_SRC=coop: another scene of this folder, run under the harness's one name for us, "villagers")
SC="$OUT/scene" && rm -rf "$SC" && mkdir -p "$SC" && cp "tools/devtest/${SCENE_SRC:-villagers}.lua" "$SC/villagers.lua"
# (MODS="aivillagers": without the Observer - the Workshop page's pictures, which must not show its eye button and finger)
cd "$PROXCOMMS" && ENABLE_MODS="${MODS:-aivillagers aivillagers_observer}" SCENE=villagers SCENE_DIR="$SC" FAKE_LLM=1 \
    FAKE_LLM_PY="$HERE/tools/devtest/${LLM:-fake}_llm.py" sh tools/devtest/run.sh "$OUT"
# (the harness stops its own fake model by name; ours with the real model is stopped here)
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.ProcessId -ne \$PID -and \$_.CommandLine -like '*devtest/real_llm.py*' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" >/dev/null 2>&1
