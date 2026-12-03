# Publishing AI Villagers to the Steam Workshop

- **Item:** 3850013811 (https://steamcommunity.com/sharedfiles/filedetails/?id=3850013811), first published
  2026-12-03 as friends only; public since 0.1.1 (2026-12-03).
- **Title:** AI Villagers (Alpha)
- **Description:** `description.txt` (Steam BBCode), pasted on the item's page.
- **Change notes:** `notes/<version>.txt`.
- **Preview:** `preview.png` (1024 x 1024).
- **Screenshots:** `screenshots/*.jpg` (1920 x 1080), in their numbered order: 1_talk, 2_work, 3_camp, 4_trap, 5_fight,
  6_night, 7_torches.
- **Mod icon:** `modicon.tex` / `modicon.xml` in the mod's root (from `modicon.png`; `icon_512.png` is the same, big).
- **Tags:** all_clients_require_mod, character, version:<the version>.
- **Required item:** Proximity Comms (Text and Voice Chat), id 3819346216 - add it under "Add/Remove Required Items".

## Remaking the pictures

1. The frames, in the game (staged scenes, no language model; through the turn broker):
   `MODS="aivillagers" KOETAMA=<a koetama build> SCENE_SRC=shots RUN_SECONDS=480 python <broker>/turn.py run --minutes 9 -- sh tools/devtest/run.sh <out>`
   then copy the chosen `<out>/shots/*.jpg` into `tools/workshop/frames/` (which ones: `SHOTS` in `make_pictures.py`).
2. `python tools/workshop/make_pictures.py` - the screenshots, `preview.png`, `icon_512.png`, `modicon.png`.
3. `python tools/ktex.py write modicon.png modicon.tex`.

## Uploading

`python tools/stage.py` stages what the game loads in `dist/aivillagers` (with `mod.manifest`; never `tools/` or the
Observer). Upload that folder with the steam-workshop-publish skill's `workshop.py publish --app 322330 --item
3850013811 --content dist/aivillagers --notes tools/workshop/notes/<version>.txt --retag version:=<version>` (DST reads
the Workshop version from the `version:` tag). Tags: all_clients_require_mod, character, version:<x>.
The screenshots are staged scenes: the villagers' actions are the mod's own functions, their lines were written for
the pictures. The numbers under "the AI costs tokens" are from the run of 2026-12-02 (four villagers, pace Lively,
DeepSeek, 29 minutes): re-measure them when the prompts change much.

## The Observer (a Workshop item of its own)

- **Item:** 3850141844 (https://steamcommunity.com/sharedfiles/filedetails/?id=3850141844), public since 2026-12-03.
- **Title:** AI Villagers Observer (Alpha). **Tags:** all_clients_require_mod, utility, version:<the version in
  `observer/modinfo.lua`>. **Required item:** AI Villagers, 3850013811 (set).
- Its page's files are in `observer/`: `description.txt`, `notes/<version>.txt`, `preview.png`, `icon_512.png`,
  `frames/`, `screenshots/` (1_follow ... 6_night). `make_pictures.py` makes them and `observer/modicon.png` (then
  `python tools/ktex.py write observer/modicon.png observer/modicon.tex`).
- The frames: `python tools/devtest/winsize.py <client_log.txt> &` (a 1920 x 1080 window for the run), then
  `SCENE_SRC=obsshots RUN_SECONDS=420 ... sh tools/devtest/run.sh <out>` through the turn broker (--minutes 9;
  RUN_SECONDS under about 400 leaves the screenshot watcher too little time).
- Upload: `python tools/stage.py observer` stages `dist/aivillagers_observer`; then `workshop.py publish --app 322330
  --item 3850141844 --content dist/aivillagers_observer --notes tools/workshop/observer/notes/<version>.txt --retag
  version:=<version>`.
- Square brackets in the description: write the keys plainly ("the [ and ] keys"); Steam mangles them inside
  `[b]` or `[noparse]`.
- The previews' lettering is IM Fell English (`fonts/`, SIL Open Font License).
