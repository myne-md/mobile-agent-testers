#!/usr/bin/env python3
"""Collect Myne agent-tester runs into one bug report with screenshots.

Usage: python3 scripts/myne_bugs.py <run-id> [<run-id> ...]
Reads runs/<id>/<persona>/results/<persona>/{findings.json,report.md,*.png}.
Writes runs/ALL-BUGS.html and runs/ALL-BUGS.md.
"""
import html
import json
import re
import sys
from collections import OrderedDict, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RUNS = ROOT / "runs"
PERSONAS = {p["id"]: p for p in json.loads((ROOT / "personas.json").read_text())}
if (ROOT / "desktop_personas.json").exists():
    PERSONAS.update({p["id"]: p for p in json.loads((ROOT / "desktop_personas.json").read_text())})

SEV_ORDER = {"blocker": 0, "major": 1, "minor": 2, "cosmetic": 3}
THEMES = [
    ("Crash & lifecycle", ("crash", "sigabrt", "panic", "destroyed mutex", "back quits", "stop_unwind")),
    ("Keyboard & sheets", ("keyboard", "sheet", "dialog", "ime", "focus", "paste")),
    ("System bars & insets", ("taskbar", "gesture", "inset", "home bar", "home indicator", "sidebar", "toolbar", "status bar")),
    ("Large text", ("200%", "20 0%", "font", "text size", "dynamic type", "accessibility")),
    ("Localization", ("english", "untranslated", "iso", "untitled", "german", "spanish", "arabic", "turkish", "digits", "locale")),
    ("RTL", ("rtl", "mirror", "bidi", "chevron")),
    ("Editor & notes", ("note", "title", "property", "task", "markdown", "editor")),
    ("Navigation", ("tab", "folder", "graph", "search", "back")),
]


def theme_for(title: str) -> str:
    t = title.lower()
    for name, keys in THEMES:
        if any(k in t for k in keys):
            return name
    return "Other"


def norm(title: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", title.lower()).strip()


def persona_label(pid: str) -> str:
    p = PERSONAS.get(pid, {})
    d = p.get("device", {}) or {}
    bits = [pid]
    if d.get("name"):
        bits.append(d["name"])
    if d.get("profile"):
        bits.append(d["profile"])
    if p.get("locale"):
        bits.append(p["locale"])
    return " / ".join(bits)


def main(run_ids):
    issues = OrderedDict()  # norm(title) -> record
    scores = []
    for run_id in run_ids:
        base = RUNS / run_id
        if not base.exists():
            print(f"skip {run_id}: {base} missing (run collect.sh first)")
            continue
        for pdir in sorted(base.iterdir()):
            f = pdir / "results" / pdir.name / "findings.json"
            if not f.exists():
                continue
            d = json.loads(f.read_text())
            pid = pdir.name
            scores.append((run_id, pid, d.get("score")))
            for i in d.get("issues", []):
                title = i.get("title", "").strip()
                if not title:
                    continue
                key = norm(title)
                rec = issues.setdefault(key, {
                    "title": title,
                    "severity": i.get("severity", "minor"),
                    "screen": i.get("screen", ""),
                    "theme": theme_for(title),
                    "personas": [],
                    "screens": [],
                })
                # keep the most severe wording/severity seen
                if SEV_ORDER.get(i.get("severity", "minor"), 9) < SEV_ORDER.get(rec["severity"], 9):
                    rec["severity"] = i.get("severity", "minor")
                for nn in i.get("screens", []):
                    img = pdir / "results" / pid / f"{nn}.png"
                    if img.exists():
                        rec["screens"].append({
                            "persona": pid,
                            "nn": nn,
                            "rel": f"{run_id}/{pid}/results/{pid}/{nn}.png",
                            "report": f"{run_id}/{pid}/results/{pid}/report.md",
                        })
                rec["personas"].append({
                    "id": pid,
                    "label": persona_label(pid),
                    "run": run_id,
                    "report": f"{run_id}/{pid}/results/{pid}/report.md",
                })

    ordered = sorted(issues.values(),
                     key=lambda r: (SEV_ORDER.get(r["severity"], 9), r["theme"], r["title"]))
    counts = defaultdict(int)
    for r in ordered:
        counts[r["severity"]] += 1

    # ---------- Markdown ----------
    md = ["# Myne agent-test bugs", ""]
    md.append(f"Runs: {', '.join(run_ids)}")
    md.append("")
    md.append("| Severity | Unique issues |")
    md.append("|---|---|")
    for s in ("blocker", "major", "minor", "cosmetic"):
        md.append(f"| {s} | {counts.get(s, 0)} |")
    md.append("")
    md.append("Screenshots are numbered PNGs in each persona folder; the numbers below link to them.")
    md.append("")
    theme = None
    for r in ordered:
        if r["theme"] != theme:
            theme = r["theme"]
            md += ["", f"## {theme}", ""]
        pids = ", ".join(sorted({p['id'] for p in r["personas"]}))
        md.append(f"- **[{r['severity']}] {r['title']}** — {pids} — {r['screen']}")
        for s in r["screens"][:6]:
            md.append(f"  - ![{s['persona']} {s['nn']}]({s['rel']}) — [{s['persona']}/{s['nn']}]({s['rel']})")
    (RUNS / "ALL-BUGS.md").write_text("\n".join(md) + "\n")

    # ---------- HTML ----------
    esc = html.escape
    h = ["""<!doctype html><meta charset="utf-8"><title>Myne agent-test bugs</title>
<style>
:root{color-scheme:light dark;--bg:#faf8f3;--fg:#1d1b18;--muted:#6b645c;--card:#fff;--line:#ded8cc}
@media (prefers-color-scheme:dark){:root{--bg:#161513;--fg:#eee9df;--muted:#a79f92;--card:#201e1b;--line:#3a352e}}
body{font:15px/1.5 system-ui,sans-serif;background:var(--bg);color:var(--fg);margin:0;padding:32px;max-width:1200px}
h1{font-size:28px;margin:0 0 8px}h2{margin-top:36px;border-top:1px solid var(--line);padding-top:18px}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px;margin:12px 0}
.sev{font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:.06em;padding:3px 7px;border-radius:5px;background:#eee;color:#333}
.blocker{background:#b3261e;color:#fff}.major{background:#a15c00;color:#fff}.minor{background:#5a6470;color:#fff}.cosmetic{background:#7a6f5f;color:#fff}
.meta{color:var(--muted);font-size:13px;margin:6px 0}
.shots{display:flex;gap:10px;flex-wrap:wrap;margin-top:10px}
.shots figure{margin:0;text-align:center}.shots img{height:260px;border:1px solid var(--line);border-radius:8px}
.shots figcaption{font-size:11px;color:var(--muted)}
code{font-size:13px}
</style>
<h1>Myne agent-test bugs</h1>"""]
    h.append(f"<p class=meta>Runs: {esc(', '.join(run_ids))} · "
             f"{len(ordered)} unique issue titles · "
             + " · ".join(f"{s}: {counts.get(s,0)}" for s in ("blocker","major","minor","cosmetic")) + "</p>")
    h.append("<p class=meta>Each agent took a numbered screenshot after every action. "
             "Click a thumbnail for the full-size PNG; the matching report is linked too.</p>")
    theme = None
    for r in ordered:
        if r["theme"] != theme:
            theme = r["theme"]
            h.append(f"<h2>{esc(theme)}</h2>")
        pids = sorted({p["id"] for p in r["personas"]})
        h.append(f"<div class=card><span class='sev {esc(r['severity'])}'>{esc(r['severity'])}</span> ")
        h.append(f"<strong>{esc(r['title'])}</strong>")
        h.append(f"<div class=meta>{esc(', '.join(pids))} · {esc(r['screen'])}</div>")
        h.append("<div class=shots>")
        for s in r["screens"][:8]:
            h.append(f"<figure><a href='{esc(s['rel'])}'><img loading=lazy src='{esc(s['rel'])}'></a>"
                     f"<figcaption>{esc(s['persona'])} · {esc(s['nn'])}</figcaption></figure>")
        h.append("</div>")
        reports = sorted({p["report"] for p in r["personas"]})
        h.append("<div class=meta>Reports: " + " · ".join(
            f"<a href='{esc(x)}'>{esc(x.split('/')[1])}</a>" for x in reports) + "</div></div>")
    (RUNS / "ALL-BUGS.html").write_text("\n".join(h) + "\n")
    print(f"wrote {RUNS/'ALL-BUGS.html'} and {RUNS/'ALL-BUGS.md'}")
    print(f"unique titles: {len(ordered)}; counts: {dict(counts)}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    main(sys.argv[1:])
