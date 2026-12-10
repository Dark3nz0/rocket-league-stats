"""Cut one image per labeled number (points, goals, assists, saves, shots) out of the photos, labeled from the truth CSV.
Cell positions come from the PaddleOCR parse (cached boxes); rows are matched to the truth by side + name. Crops use exactly the
cut `ocr_engine.reread` uses, so the fine-tuned recogniser sees what it will see in use. Output in PaddleOCR recognition format:
  .cache/cells/{train,val}/images/*.png  and  .cache/cells/{train,val}/label.txt   (image path <TAB> text)
train = dev photos, val = held-out photos (never trained on). Run with the paddle virtualenv python (needs opencv)."""
from __future__ import annotations

import collections
import json
import os
import sys

import cv2

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
from ocr_engine import parser as P  # noqa: E402
from ocr_engine.cells import crop  # noqa: E402
from ocr_engine.scoring import fold, load_truth, split, yes  # noqa: E402
from ocr_engine.types import TextBox  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(HERE, "..", ".cache", "cells")
COLS = ["points", "goals", "assists", "saves", "shots"]


def main():
    truth = load_truth(os.path.join(ROOT, "legacy/data/final.csv"))
    dev, hold = split(list(truth))
    names, bots = collections.Counter(), set()
    for p in dev:
        for r in truth[p]:
            names[r["player_name"]] += 1
            if yes(r["bot"]): bots.add(r["player_name"])
    ctx = P.Context(known_names=list(names), bot_names=bots, human_names={n for n in names if n not in bots})
    counts = collections.Counter()
    for part, photos in (("train", dev), ("val", hold)):
        os.makedirs(os.path.join(OUT, part, "images"), exist_ok=True)
        lines = []
        for p in photos:
            f = os.path.join(HERE, "..", ".cache", "paddleocr", p + ".json")
            if not os.path.exists(f): continue
            d = P.parse([TextBox(**b) for b in json.load(open(f))], ctx)
            by = {(r["side"], fold(r["playerName"])): r for r in d.get("players", [])}
            img = cv2.imread(os.path.join(ROOT, "legacy/data/screenshots", p))
            for tr in truth[p]:
                row = by.get((tr["side"].upper(), fold(tr["player_name"])))
                if not row: continue
                for c in COLS:
                    at = (row.get("at") or {}).get(c)
                    if not at: continue
                    im = crop(img, *at)
                    if im is None: continue
                    name = f"{p[6:-4]}_{fold(tr['player_name'])}_{c}.png"
                    cv2.imwrite(os.path.join(OUT, part, "images", name), im)
                    lines.append(f"images/{name}\t{tr[c].strip()}")
                    counts[part] += 1
        open(os.path.join(OUT, part, "label.txt"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
    print(dict(counts))


main()
