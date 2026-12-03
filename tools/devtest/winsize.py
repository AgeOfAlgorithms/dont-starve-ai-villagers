"""Dev only: gives the test's Don't Starve Together window a 1920 x 1080 picture for a run's screenshots, and its own
size back when the scene prints DONE (the game remembers its window's size).

    python tools/devtest/winsize.py <client_log.txt> [seconds]     (started beside tools/devtest/run.sh)
"""
import ctypes
import os
import subprocess
import sys
import time
from ctypes import wintypes

user32 = ctypes.windll.user32
W, H = 1920, 1080


def window():
    out = subprocess.run(["tasklist", "/FI", "IMAGENAME eq dontstarve_steam_x64.exe", "/FO", "CSV", "/NH"],
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        parts = line.strip('"').split('","')
        if len(parts) > 1 and parts[1].isdigit():
            pid, found = int(parts[1]), []

            @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
            def each(h, _):
                p = wintypes.DWORD()
                user32.GetWindowThreadProcessId(h, ctypes.byref(p))
                if p.value == pid and user32.IsWindowVisible(h) and user32.GetWindowTextLengthW(h) > 0:
                    found.append(h)
                return True
            user32.EnumWindows(each, 0)
            if found:
                return found[0]
    return None


def size(h, w, hgt):
    user32.SetWindowPos(h, 0, 0, 0, w, hgt, 0x0002 | 0x0004 | 0x0010)     # (no move, no z-order, not activated)


def main(log, seconds, back=None):
    t0, h, old = time.time(), None, None
    while time.time() - t0 < seconds:
        if h is None:
            h = window()
            if h:
                time.sleep(1.5)
                r, c = wintypes.RECT(), wintypes.RECT()
                user32.GetWindowRect(h, ctypes.byref(r))
                user32.GetClientRect(h, ctypes.byref(c))
                now = (r.right - r.left, r.bottom - r.top)
                old = back or now
                size(h, W + now[0] - c.right, H + now[1] - c.bottom)
                print("window", old, "->", W, "x", H, "inside", flush=True)
        elif os.path.exists(log) and any(k in open(log, "rb").read() for k in (b"[PCTEST] DONE", b"[PCTEST] ERROR")):
            time.sleep(2.5)                                                # (the last frame saved first)
            size(h, *old)
            print("window back to", old, flush=True)
            return
        time.sleep(0.5)


if __name__ == "__main__":
    # (a third and fourth argument: the size to give back, when an earlier run ended before it could)
    main(sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 420,
         (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else None)
