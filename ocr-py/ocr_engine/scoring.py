"""Truth loading, the dev/holdout split and photo comparison. Used by tools/tune.py (and mirrors scripts/ocr_eval.py)."""
from __future__ import annotations

import csv
import re
from collections import OrderedDict

FIELDS = "screenshot,mode,blue_score,orange_score,went_overtime,side,player_name,points,goals,assists,saves,shots,mvp,bot".split(",")
NUM = ["points", "goals", "assists", "saves", "shots"]


def fold(s: str) -> str:
    """Name key: case-insensitive, 0/O/Ø one letter, i/l/1/| one letter (the confusions OCR makes), other punctuation dropped."""
    s = s.lower().replace("ø", "0").replace("o", "0")
    s = re.sub(r"[il1|!]", "l", s)
    return re.sub(r"[^a-z0-9]", "", s)


def load_truth(path: str) -> "OrderedDict[str, list[dict]]":
    with open(path, encoding="utf-8-sig") as f:
        first = f.readline(); f.seek(0)
        rows = list(csv.DictReader(f, fieldnames=None if first.startswith("screenshot,") else FIELDS))
    out: "OrderedDict[str, list[dict]]" = OrderedDict()
    for r in rows:
        out.setdefault(r["screenshot"].strip(), []).append(r)
    return out


def split(photos: list[str]) -> tuple[list[str], list[str]]:
    """Deterministic: every third photo (by name) is held out and never used for tuning."""
    photos = sorted(photos)
    return [p for i, p in enumerate(photos) if i % 3], [p for i, p in enumerate(photos) if i % 3 == 0]


def yes(v) -> bool: return str(v).strip().lower() in ("yes", "true", "1", "y")


def compare(draft: dict, truth: list[dict]) -> tuple[int, int, list[str]]:
    """-> (cells ok, cells total, problems). A cell is one of the 5 numbers, mvp or bot of a truth row (name+side must match)."""
    t0 = truth[0]
    total = len(truth) * 7
    if not draft.get("players"):
        return 0, total, ["nothing read"]
    bad: list[str] = []
    if (draft.get("mode") or "").upper() != t0["mode"].upper():
        bad.append(f"mode {draft.get('mode')} != {t0['mode']}")
    if (str(draft.get("blueScore")), str(draft.get("orangeScore"))) != (t0["blue_score"].strip(), t0["orange_score"].strip()):
        bad.append(f"score {draft.get('blueScore')}-{draft.get('orangeScore')} != {t0['blue_score']}-{t0['orange_score']}")
    pool = list(draft["players"]); ok = 0
    for tr in truth:
        hit = next((x for x in pool if x["side"].upper() == tr["side"].upper() and fold(x["playerName"]) == fold(tr["player_name"])), None)
        if hit is None:
            bad.append(f"missing {tr['side']} {tr['player_name']}"); continue
        pool.remove(hit)
        for c in NUM:
            if str(hit.get(c)) == tr[c].strip(): ok += 1
            else: bad.append(f"{tr['player_name']} {c}: {hit.get(c)} != {tr[c]}")
        for c in ("mvp", "bot"):
            if bool(hit.get(c)) == yes(tr[c]): ok += 1
            else: bad.append(f"{tr['player_name']} {c}: {bool(hit.get(c))} != {tr[c]}")
    bad += [f"extra row {x['side']} {x['playerName']}" for x in pool]
    return ok, total, bad
