# Publishing AI Villagers to the Steam Workshop

- **Title:** AI Villagers (Alpha)
- **Description:** `description.txt` (Steam BBCode), pasted on the item's page.
- **Change notes:** `notes/<version>.txt`.
- **Preview:** `preview.png` (1024 x 1024).
- **Screenshots:** `screenshots/*.jpg` (1920 x 1080), in their numbered order: 1_talk, 2_work, 3_camp, 4_trap, 5_fight,
  6_night, 7_torches.
- **Mod icon:** `modicon.tex` / `modicon.xml` in the mod's root (from `modicon.png`; `icon_512.png` is the same, big).
- **Tags:** Character, Interface (DST's own), and "all_clients_require_mod".
- **Required item:** Proximity Comms (Text and Voice Chat), id 3819346216 - add it under "Add/Remove Required Items".

## Remaking the pictures

1. The frames, in the game (staged scenes, no language model; through the turn broker):
   `MODS="aivillagers" KOETAMA=<a koetama build> SCENE_SRC=shots RUN_SECONDS=480 python <broker>/turn.py run --minutes 9 -- sh tools/devtest/run.sh <out>`
   then copy the chosen `<out>/shots/*.jpg` into `tools/workshop/frames/` (which ones: `SHOTS` in `make_pictures.py`).
2. `python tools/workshop/make_pictures.py` - the screenshots, `preview.png`, `icon_512.png`, `modicon.png`.
3. `python tools/ktex.py write modicon.png modicon.tex`.

## Uploading

Upload from the folder `sh tools/install.sh` makes (only what the game loads - never `tools/`), with the game's name
"(local dev)" taken off the mod's name. Upload hidden first, try it with a friend, then make it public.
The numbers under "the AI costs tokens" are from the runs of 2026-11-20/21 (four villagers, pace Lively, DeepSeek):
re-measure them when the prompts change much.
