"""Combine the drafts of several engines into one more certain draft (weighted vote per cell).

Rows are matched by side + folded name. A cell takes the value with the highest total weight; weights are each engine's
measured accuracy, so the best engine wins unless two weaker ones agree against it. A row only one weaker engine saw is
ignored; a row the best engine missed is added when the others (together) outweigh it. `certainty` per row = share of
the total weight that agreed with the chosen values.
"""
from __future__ import annotations

from collections import defaultdict

from .scoring import NUM, fold


def combine(drafts: list[dict], weights: list[float]) -> dict:
    pairs = [(d, w) for d, w in zip(drafts, weights) if d and d.get("players")]
    if not pairs:
        return {}
    base, _ = max(pairs, key=lambda p: p[1])
    total = sum(w for _, w in pairs)
    rows = defaultdict(list)              # (side, folded name) -> [(row, weight)]
    for d, w in pairs:
        for r in d["players"]:
            rows[(r["side"].upper(), fold(r["playerName"]))].append((r, w))
    players = []
    for key, items in rows.items():
        if sum(w for _, w in items) * 2 < total and not any(r is q for r, _ in items for q in base["players"]):
            continue                      # seen by a minority only and not by the best engine
        out = dict(max(items, key=lambda i: i[1])[0])
        agree = 0.0
        for cell in NUM + ["mvp", "bot"]:
            votes = defaultdict(float)
            for r, w in items:
                if cell in r.get("unread", {}):
                    continue              # the engine never saw this digit: no vote (its 0 is a default, not a reading)
                votes[r.get(cell)] += w
            if not votes:
                votes[0] = 1.0
            best = max(votes, key=votes.get)
            out[cell] = best
            agree += votes[best] / sum(votes.values())
        out["certainty"] = round(agree / (len(NUM) + 2), 3)
        players.append(out)
    bysize = {s: sum(1 for p in players if p["side"].upper() == s) for s in ("BLUE", "ORANGE")}
    goals = {s: sum(p["goals"] for p in players if p["side"].upper() == s) for s in ("BLUE", "ORANGE")}
    winner = base.get("winner") or ("BLUE" if goals["BLUE"] > goals["ORANGE"] else "ORANGE" if goals["ORANGE"] > goals["BLUE"] else None)
    for p in players:
        p["mvp"] = False
    top = max((p for p in players if p["side"].upper() == winner), key=lambda p: p["points"], default=None)
    if top:
        top["mvp"] = True
    mode = {2: "2V2", 3: "3V3", 4: "4V4"}.get(max(bysize.values()))
    return {"mode": mode, "blueScore": goals["BLUE"], "orangeScore": goals["ORANGE"], "winner": winner, "players": players}


def fill_unread(base: dict, others: list[dict]) -> int:
    """C-17: cells the base engine never saw (`unread`) take the reading of another engine that did see them, in the given order.
    Only unread cells change; a cell the base engine read is never overridden. Returns how many cells were filled."""
    filled = 0
    for row in base.get("players", []):
        un = row.get("unread") or {}
        if not un:
            continue
        key = (row["side"].upper(), fold(row["playerName"]))
        for other in others:
            match = next((r for r in other.get("players", []) if (r["side"].upper(), fold(r["playerName"])) == key), None)
            if not match:
                continue
            for col in list(un):
                if col not in (match.get("unread") or {}):
                    row[col] = match[col]
                    del un[col]
                    filled += 1
    return filled
