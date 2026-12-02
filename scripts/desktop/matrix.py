"""Builds the Linux desktop job matrix.

Env: PERSONAS (comma-separated ids from desktop_personas.json, "all", "none").
Prints linux=<json> for $GITHUB_OUTPUT.
"""
import json
import os

wanted = [p.strip() for p in os.environ.get("PERSONAS", "").split(",") if p.strip()]
personas = {p["id"]: p for p in json.load(open("desktop_personas.json", encoding="utf-8"))}
if wanted == ["none"]:
    wanted = []
elif wanted == ["all"]:
    wanted = list(personas)
missing = [p for p in wanted if p not in personas]
if missing:
    raise SystemExit(f"Unknown desktop personas: {missing}")
rows = []
for pid in wanted:
    p = personas[pid]
    d = p.get("device", {})
    rows.append({
        "persona": pid,
        "device": d.get("name", "Linux desktop"),
        "screen": d.get("screen", "1920x1080"),
        "scale": str(d.get("scale", 1.0)),
        "locale": p.get("locale", "en-US"),
        "theme": d.get("theme", "dark"),
        "keyboard_only": "true" if d.get("keyboard_only") else "false",
    })
print("linux=" + json.dumps(rows, ensure_ascii=False))
