"""Read-only profiler for the legacy SQLite file. Run BEFORE the ETL.

Shows row counts, the JSON shapes found in matches.players / matches.myStats,
distinct modes/outcomes, date formats and name variants, so the ETL parser can
be checked against real data.

    python profile_sqlite.py [path]     # default: ../legacy/data/rocket_ia.db
"""
import collections
import json
import re
import sqlite3
import sys


def shape(v):
    if isinstance(v, list):
        return "list[" + (shape(v[0]) if v else "") + "]"
    if isinstance(v, dict):
        return "{" + ",".join(sorted(v.keys())) + "}"
    return type(v).__name__


def main(path):
    con = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    con.row_factory = sqlite3.Row
    for (t,) in con.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"):
        n = con.execute('SELECT COUNT(*) FROM "%s"' % t).fetchone()[0]
        print(f"{t}: {n} rows")

    rows = con.execute("SELECT * FROM matches").fetchall()
    for col in ("players", "myStats"):
        shapes, bad = collections.Counter(), []
        for r in rows:
            if not r[col]:
                shapes["<empty>"] += 1
                continue
            try:
                shapes[shape(json.loads(r[col]))] += 1
            except ValueError:
                bad.append(r["id"])
        print(f"\nmatches.{col} shapes:")
        for s, n in shapes.most_common():
            print(f"  {n:5d}  {s}")
        if bad:
            print(f"  INVALID JSON ids: {bad[:20]}")

    for col in ("mode", "outcome", "teamBlueName", "teamOrangeName"):
        c = collections.Counter(r[col] for r in rows)
        print(f"\nmatches.{col}: {len(c)} distinct; top: {c.most_common(10)}")

    fmts = collections.Counter(re.sub(r"\d", "9", r["date"] or "<null>") for r in rows)
    print("\nmatches.date formats:", dict(fmts))
    print("tie scores:", sum(1 for r in rows if r["blueScore"] == r["orangeScore"]))
    print("null scores:", sum(1 for r in rows if r["blueScore"] is None or r["orangeScore"] is None))

    names = collections.defaultdict(set)
    for r in rows:
        for col in ("players", "myStats"):
            if not r[col]:
                continue
            try:
                p = json.loads(r[col])
            except ValueError:
                continue
            if isinstance(p, dict) and {k.lower() for k in p} & {"blue", "orange"}:
                p = [e for v in p.values() if isinstance(v, list) for e in v]
            items = p if isinstance(p, list) else ([p] if "name" in p else [{"name": k} for k in p])
            for it in items:
                n = (it.get("name") or it.get("player")) if isinstance(it, dict) else None
                if n:
                    names[re.sub(r"\s+", " ", n.strip()).lower()].add(n)
    variants = {k: v for k, v in names.items() if len(v) > 1}
    print(f"\nplayer names: {len(names)} distinct (case-insens.); spelling variants: {variants}")


if __name__ == "__main__":
    import os
    default = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "legacy", "data", "rocket_ia.db")
    main(sys.argv[1] if len(sys.argv) > 1 else default)
