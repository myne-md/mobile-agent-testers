"""Screenshot + accessibility tree for the Linux desktop testers.

Usage: python3 scripts/desktop/screen.py results/<persona> NN

The PNG is scaled down (max 1280 px wide) to keep model tokens sane. Positions
printed below are in SCREEN pixels, ready for `xdotool mousemove X Y click 1`;
the file says by how much the image itself was scaled.

The AT-SPI tree is best effort: WebKitGTK sometimes exposes the whole web area
as one node. If it is empty, the screenshot is still the source of truth.
"""
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

try:
    from PIL import Image
except Exception:  # Pillow is installed by the workflow; keep the script usable without it
    Image = None

out = Path(sys.argv[1])
nn = sys.argv[2]
out.mkdir(parents=True, exist_ok=True)
raw = out / f"{nn}-raw.png"

shot = subprocess.run(["scrot", "-o", str(raw)], capture_output=True, text=True)
if shot.returncode != 0 or not raw.exists():
    subprocess.run(["import", "-window", "root", str(raw)], capture_output=True, text=True)
if not raw.exists():
    print(f"::error::screenshot failed: {shot.stderr.strip()[:300]}")
    sys.exit(1)

w, h = 0, 0
factor = 1.0
if Image is not None:
    img = Image.open(raw).convert("RGB")
    w, h = img.size
    target = min(1280, w)
    factor = w / target
    if target != w:
        img = img.resize((target, round(h / factor)), Image.Resampling.LANCZOS)
    img.save(out / f"{nn}.png")
else:
    shutil.copyfile(raw, out / f"{nn}.png")

if not w or not h:
    try:
        geo = subprocess.run(["xdotool", "getdisplaygeometry"], capture_output=True, text=True).stdout.split()
        w, h = int(geo[0]), int(geo[1])
    except Exception:
        w, h = 1920, 1080
raw.unlink(missing_ok=True)
print(f"screenshot: {out}/{nn}.png ({w}x{h} screen; image scaled by {factor:.3f}; "
      f"positions printed below are SCREEN pixels)")

# ----- accessibility tree -------------------------------------------------
elements = []


def add(role, name, x, y, ww, hh):
    if not name or ww <= 0 or hh <= 0:
        return
    if not (0 <= x < w and 0 <= y < h):
        return
    key = (role, name, x, y)
    if key in seen:
        return
    seen.add(key)
    elements.append({"role": role, "name": name[:120],
                     "x": int(x), "y": int(y), "w": int(ww), "h": int(hh),
                     "cx": int(x + ww / 2), "cy": int(y + hh / 2)})


def walk(acc, depth=0):
    if len(elements) >= 250 or depth > 25:
        return
    try:
        role = acc.getRoleName() or ""
        name = (acc.name or "").strip()
        ext = acc.getExtents(0)  # pyatspi.DESKTOP_COORDS
        add(role, name, ext.x, ext.y, ext.width, ext.height)
        for i in range(acc.childCount):
            walk(acc.getChildAtIndex(i), depth + 1)
    except Exception:
        return


seen = set()
try:
    import pyatspi

    desktop = pyatspi.Registry.getDesktop(0)
    found = False
    for app in desktop:
        try:
            if "myne" in (app.name or "").lower():
                found = True
                for i in range(app.childCount):
                    walk(app.getChildAtIndex(i))
        except Exception:
            continue
    if not found:
        # Fall back to any application whose frame title mentions Myne.
        for app in desktop:
            try:
                for i in range(app.childCount):
                    frame = app.getChildAtIndex(i)
                    if "myne" in (frame.name or "").lower():
                        found = True
                        walk(frame)
            except Exception:
                continue
    if not found:
        print("AT-SPI: no Myne application found (screenshot only)")
except Exception as e:  # pyatspi missing or no session bus
    print(f"AT-SPI unavailable: {type(e).__name__}: {e}")

# Only the roles an agent can act on, plus labels that carry context.
ROLES = {"push button", "toggle button", "entry", "text", "link", "check box",
         "radio button", "combo box", "tab", "menu item", "page tab", "label",
         "document web", "list item", "table cell", "slider"}
visible = [e for e in elements if e["role"] in ROLES]
for e in visible[:160]:
    extra = f" \"{e['name'][:60]}\"" if e["name"] else ""
    print(f"- {e['role']}{extra} centre=({e['cx']},{e['cy']}) box=({e['x']},{e['y']},{e['w']},{e['h']})")
if not visible:
    print("AT-SPI: no named controls (use the screenshot)")
(out / f"{nn}.json").write_text(json.dumps({"screen": [w, h], "scale": factor,
                                            "elements": visible}, ensure_ascii=False, indent=1))
