"""Stages what the game loads, for the Steam Workshop (never tools/ or the docs' sources): the mod in dist/aivillagers,
or the Observer (a Workshop item of its own) in dist/aivillagers_observer.

    python tools/stage.py             (from the mod's folder; prints the staged folder and the version)
    python tools/stage.py observer

mod.manifest is written too (DST's Mod Uploader makes it; DST loads a Workshop mod's scripts only when their paths are
in it): "MNFS", version 1, the file count, then each file's path hash (sdbm of the lower-case path with "/", every file
but the manifest) - the same as Proximity Comms' tools/publish.py. Upload the folder with the steam-workshop-publish
skill's workshop.py; the item's tags must hold "version:<modinfo's version>" (DST reads the Workshop version from it).
"""
import os
import re
import shutil
import struct
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

OBSERVER = len(sys.argv) > 1 and sys.argv[1] == "observer"
SRC = os.path.join(ROOT, "observer") if OBSERVER else ROOT
STAGE = os.path.join(ROOT, "dist", "aivillagers_observer" if OBSERVER else "aivillagers")
FILES = ["modinfo.lua", "modmain.lua", "modicon.tex", "modicon.xml"] + ([] if OBSERVER else ["README.md"])
DIRS = ["scripts", "images"] if OBSERVER else ["scripts"]


def sdbm(s):
    h = 0
    for c in s:
        h = (ord(c) + (h << 6) + (h << 16) - h) & 0xFFFFFFFF
    return h


def manifest(folder):
    paths = sorted(os.path.relpath(os.path.join(r, f), folder).replace("\\", "/").lower()
                   for r, _, fs in os.walk(folder) for f in fs if f.lower() != "mod.manifest")
    return b"MNFS" + struct.pack("<II", 1, len(paths)) + b"".join(struct.pack("<I", sdbm(p)) for p in paths)


def stage():
    if os.path.isdir(STAGE):
        shutil.rmtree(STAGE)
    os.makedirs(STAGE)
    for f in FILES:
        shutil.copy2(os.path.join(SRC, f), os.path.join(STAGE, f))
    shutil.copy2(os.path.join(ROOT, "LICENSE"), os.path.join(STAGE, "LICENSE"))
    for d in DIRS:
        # (the pictures' .png sources stay behind: the game loads the .tex and .xml)
        shutil.copytree(os.path.join(SRC, d), os.path.join(STAGE, d), ignore=shutil.ignore_patterns("__pycache__", "*.png"))
    modinfo = open(os.path.join(STAGE, "modinfo.lua"), encoding="utf-8").read()
    if "(local dev)" in modinfo:
        raise SystemExit("the staged modinfo.lua is a local dev copy's")
    version = re.search(r'^version = "([^"]+)"', modinfo, re.M).group(1)
    open(os.path.join(STAGE, "mod.manifest"), "wb").write(manifest(STAGE))
    n = sum(len(fs) for _, _, fs in os.walk(STAGE))
    size = sum(os.path.getsize(os.path.join(r, f)) for r, _, fs in os.walk(STAGE) for f in fs)
    print(f"staged {n} files, {size // 1024} KB, in {STAGE} (version {version})")
    return version


if __name__ == "__main__":
    stage()
