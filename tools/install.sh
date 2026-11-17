#!/bin/sh
# Copies the mod (only what the game loads) into DST's mods folder as "aivillagers" (local development), named
# "... (local dev)" in the game's mod list. Run from the mod's folder: sh tools/install.sh
GAME="/c/Program Files (x86)/Steam/steamapps/common/Don't Starve Together"
DST="${DST:-$GAME}"
DEST="$DST/mods/aivillagers"
rm -rf "$DEST"
mkdir -p "$DEST"
cp modinfo.lua modmain.lua "$DEST/"
sed -i 's/^name = "\(.*\)"$/name = "\1 (local dev)"/' "$DEST/modinfo.lua"
cp -r scripts "$DEST/"
diff -r scripts "$DEST/scripts" >/dev/null && echo "installed: $DEST"
# (the Observer mod, a mod of its own: mods/aivillagers_observer)
OBS="$DST/mods/aivillagers_observer"
rm -rf "$OBS" && mkdir -p "$OBS" && cp observer/modinfo.lua observer/modmain.lua "$OBS/"
sed -i 's/^name = "\(.*\)"$/name = "\1 (local dev)"/' "$OBS/modinfo.lua"
echo "installed: $OBS"
