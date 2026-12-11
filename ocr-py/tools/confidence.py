"""How trustworthy is the "needs review" signal? For the held-out photos: of the photos with no flags, how many are really right,
and how many wrong photos does the flag catch.  python tools/confidence.py (paddle venv python)"""
from __future__ import annotations

import collections, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, ".."))
from ocr_engine import parser as P
from ocr_engine.digits import DigitReader, verify
from ocr_engine.review import review_flags
from ocr_engine.scoring import compare, load_truth, split, yes
from ocr_engine.types import TextBox
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
truth = load_truth(os.path.join(ROOT, "legacy/data/final.csv"))
dev, hold = split(list(truth))
names, bots = collections.Counter(), set()
for p in dev:
    for r in truth[p]:
        names[r["player_name"]] += 1
        if yes(r["bot"]): bots.add(r["player_name"])
sys.argv = ["x"]
ns = {"__file__": os.path.join(HERE, "tune.py")}
exec(compile(open(os.path.join(HERE, "tune.py")).read().replace("\nmain()\n", "\n"), "t", "exec"), ns)
ctx = P.Context(known_names=list(names), bot_names=bots, human_names={n for n in names if n not in bots}, noise=ns["learn_noise"](os.path.join(HERE, "..", ".cache", os.environ.get("OCR_CACHE", "paddleocr")), dev, names))
dr = DigitReader()
for label, photos in (("holdout", hold), ("dev", dev)):
    tab = collections.Counter(); reasons = collections.Counter(); missed = []
    for p in photos:
        d = P.parse([TextBox(**b) for b in json.load(open(os.path.join(HERE, "..", ".cache", os.environ.get("OCR_CACHE", "paddleocr"), p + ".json")))], ctx)
        if d: verify(d, os.path.join(ROOT, "legacy/data/screenshots", p), dr, unsure_conf=float(os.environ.get('UNSURE', '0.5')))
        flags = review_flags(d, names)
        ok = not compare(d, truth[p])[2]
        tab[("flagged" if flags else "clean", "right" if ok else "wrong")] += 1
        for f in flags: reasons[f.split(" ")[0] + " " + f.split(" ")[1]] += 1
        if not flags and not ok: missed.append(p)
    n = len(photos)
    print(f"{label}: {n} photos")
    print(f"  clean & right {tab[('clean','right')]}, clean & WRONG {tab[('clean','wrong')]}, flagged & wrong {tab[('flagged','wrong')]}, flagged & right {tab[('flagged','right')]}")
    c = tab[('clean','right')] + tab[('clean','wrong')]
    print(f"  accuracy of photos with no flag: {100*tab[('clean','right')]/max(c,1):.1f}%  ({c} of {n} photos need no review)")
    w = tab[('flagged','wrong')] + tab[('clean','wrong')]
    print(f"  wrong photos caught by a flag: {tab[('flagged','wrong')]} of {w}")
    print("  flag reasons:", dict(reasons.most_common(6)))
    print("  wrong but not flagged:", [m[6:-4] for m in missed])
