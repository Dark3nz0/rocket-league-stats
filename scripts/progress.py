#!/usr/bin/env python3
"""Writes docs/PROGRESS.md: how far the project is, by area and over time, from the status column of docs/TASKS.md.
Run from anywhere: python3 scripts/progress.py   (the history comes from git log of docs/TASKS.md)"""
import collections, os, re, subprocess

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ID = re.compile(r"^[A-Z]+(-[A-Z]+)?-\d+[a-z]?(\.\d+)?$")
STATUS = re.compile(r"^(DONE|TODO|PARTLY DONE|PENDING|BACK BURNER|BLOCKED|IN PROGRESS)", re.I)
AREAS = {"A": "API", "AS": "Asset storage", "BP": "Blueprint and contract", "BOT": "Bots dashboard", "C": "Capture and Discord bot", "DB": "Database",
         "DOC": "Documentation", "DQ": "Data quality", "F": "Frontend", "L": "Long-term operations", "OPS": "Operations", "QA": "Quality",
         "SEC": "Security", "SK": "Skills and ratings", "SRC": "Legacy import", "TN": "Side tournaments"}
WEIGHT = {"DONE": 1.0, "PARTLY DONE": 0.5}


def parse(text):
    """-> list of (area prefix, status) for every task row; rows without a readable status count as DONE only when marked so."""
    out = []
    for line in text.splitlines():
        if not line.startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) < 3 or not ID.match(cells[0]):
            continue
        # the status is the last cell in nearly every table; otherwise take a short cell (a long description starting with "Pending" is not a status)
        last = STATUS.match(cells[-1])
        if last:
            status = last.group(1).upper()
        else:
            short = [c for c in cells[1:] if len(c) <= 40]
            status = next((m.group(1).upper() for m in (STATUS.match(c) for c in reversed(short)) if m), "UNKNOWN")
        out.append((re.match(r"^[A-Z]+", cells[0]).group(0), status))
    return out


def pct(rows):
    known = [s for _, s in rows if s != "UNKNOWN"]
    return 100 * sum(WEIGHT.get(s, 0) for s in known) / len(known) if known else 0


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], capture_output=True, text=True).stdout


def history():
    commits = [l.split(" ", 1) for l in git("log", "--format=%H %cs", "--", "docs/TASKS.md").splitlines()][::-1]
    points = []
    for sha, day in commits:
        rows = parse(git("show", f"{sha}:docs/TASKS.md"))
        if len(rows) >= 10:
            points.append((day, round(pct(rows), 1), len(rows)))
    by_day = collections.OrderedDict((d, (p, n)) for d, p, n in points)   # last commit of a day wins
    items = list(by_day.items())
    if len(items) > 24:
        step = (len(items) - 1) / 23
        items = [items[round(i * step)] for i in range(24)]
    return items


def bar(p, width=20):
    n = round(p / 100 * width)
    return "█" * n + "░" * (width - n)


def main():
    rows = parse(open(os.path.join(ROOT, "docs", "TASKS.md")).read())
    total = collections.Counter(s for _, s in rows)
    by_area = collections.OrderedDict()
    for a, s in rows:
        by_area.setdefault(a, []).append((a, s))
    hist = history()
    L = ["# Project progress", "",
         "Generated from the status column of [TASKS.md](TASKS.md) by `python3 scripts/progress.py`; do not edit by hand. "
         "Done counts 1 and partly done 0.5, every task weighs the same (it counts tasks, not effort). Tasks whose status cannot be read are left out.", "",
         f"## Overall: {pct(rows):.0f}% ({sum(1 for _, s in rows if s != 'UNKNOWN')} tasks with a readable status, {sum(1 for _, s in rows if s == 'UNKNOWN')} left out)", "", "```", f"{bar(pct(rows), 40)} {pct(rows):.0f}%", "```", ""]
    L += ["```mermaid", "pie showData title Tasks by status"]
    for s in ("DONE", "PARTLY DONE", "TODO", "PENDING", "BACK BURNER", "BLOCKED", "IN PROGRESS", "UNKNOWN"):
        if total[s]:
            L.append(f'    "{s.title()}" : {total[s]}')
    L += ["```", "", "## By area", "", "| Area | Progress | Done | Open |", "|---|---|---|---|"]
    for a, rs in sorted(by_area.items(), key=lambda kv: -pct(kv[1])):
        done = sum(1 for _, s in rs if s == "DONE")
        opn = sum(1 for _, s in rs if s in ("TODO", "PENDING", "PARTLY DONE", "BACK BURNER", "BLOCKED", "IN PROGRESS"))
        L.append(f"| {AREAS.get(a, a)} | `{bar(pct(rs), 16)}` {pct(rs):.0f}% | {done} | {opn} |")
    if len(hist) >= 2:
        days = [d[5:] if d[:4] == hist[-1][0][:4] else d for d, _ in hist]
        L += ["", "## Over time", "", "Percent done at the last change of TASKS.md on each day.", "", "```mermaid", "xychart-beta",
              '    title "Progress (%)"', "    x-axis [" + ", ".join(f'"{d}"' for d in days) + "]",
              '    y-axis "done %" 0 --> 100', "    line [" + ", ".join(str(p) for _, (p, _) in hist) + "]", "```", "",
              "| Day | Done % | Tasks tracked |", "|---|---|---|"]
        L += [f"| {d} | {p} | {n} |" for d, (p, n) in hist[-8:]]
    L += ["", "## Open work by area", ""]
    for a, rs in by_area.items():
        n = sum(1 for _, s in rs if s not in ("DONE", "UNKNOWN"))
        if n:
            L.append(f"- {AREAS.get(a, a)}: {n}")
    open(os.path.join(ROOT, "docs", "PROGRESS.md"), "w").write("\n".join(L) + "\n")
    print(f"wrote docs/PROGRESS.md: {pct(rows):.0f}% of {len(rows)} tasks, {len(hist)} history points")


main()
