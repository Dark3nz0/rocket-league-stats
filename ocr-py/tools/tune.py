"""Score the parser on cached boxes against the truth CSV, dev and holdout separately. Seconds per run.
  python tools/tune.py --engine paddleocr [--truth ../legacy/data/final.csv] [--show 15]
Anything learned from the truth (known names, bot names) comes from the DEV photos only; the holdout stays unseen."""
from __future__ import annotations

import argparse
import collections
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from ocr_engine import parser as P  # noqa: E402
from ocr_engine.scoring import compare, load_truth, split, yes  # noqa: E402
from ocr_engine.types import TextBox  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def learn(truth, dev):
    names, bots = collections.Counter(), set()
    for p in dev:
        for r in truth[p]:
            names[r["player_name"]] += 1
            if yes(r["bot"]): bots.add(r["player_name"])
    return names, bots


def learn_noise(cache, dev, names, min_photos=6):
    """Texts seen in many dev photos that are not numbers, known names, column titles or team words: titles and UI labels."""
    from ocr_engine.scoring import fold
    seen = collections.Counter()
    known = {fold(n) for n in names}
    for p in dev:
        f = os.path.join(cache, p + ".json")
        if not os.path.exists(f): continue
        keys = {fold(b["text"]) for b in json.load(open(f))}
        seen.update(k for k in keys if k and not k.isdigit())
    skip = {fold(w) for ws in list(P.COLUMNS.values()) + list(P.TEAMS.values()) for w in ws} | {fold(w) for w in P.WINNER_WORDS}
    import difflib
    def namelike(k): return any(difflib.SequenceMatcher(None, k, n).ratio() >= 0.7 for n in known)
    return [k for k, c in seen.items() if c >= min_photos and k not in known and k not in skip and len(k) > 3 and not namelike(k)]


WEIGHTS = {"paddleocr": 0.98, "rapidocr": 0.90, "easyocr": 0.65}


def load_boxes(cache, p):
    f = os.path.join(cache, p + ".json")
    return [TextBox(**b) for b in json.load(open(f))] if os.path.exists(f) else None


def run(engine, truth, cache, photos, ctx, reread=None, digits=None):
    ens = engine.startswith("ensemble:")
    fill = engine.startswith("fill:")
    tot = ok = full = n = nothing = 0
    probs = collections.Counter(); per = {}
    for p in photos:
        if fill:
            from ocr_engine.ensemble import fill_unread
            names_ = engine.split(":")[1].split(",")
            ds = []
            for n_ in names_:
                bx = load_boxes(os.path.join(HERE, "..", ".cache", n_), p)
                ds.append(P.parse(bx, ctx) if bx else {})
            d = ds[0]
            if d:
                fill_unread(d, ds[1:])
        elif ens:
            from ocr_engine.ensemble import combine
            names_ = engine.split(":")[1].split(",")
            ds = []
            for n_ in names_:
                bx = load_boxes(os.path.join(HERE, "..", ".cache", n_), p)
                ds.append(P.parse(bx, ctx) if bx else {})
            d = combine(ds, [WEIGHTS[n_] for n_ in names_])
        else:
            boxes = load_boxes(cache, p)
            if boxes is None: continue
            d = P.parse(boxes, ctx)
            if digits and d:
                from ocr_engine.digits import verify
                verify(d, os.path.join(ROOT, 'legacy/data/screenshots', p), digits)
            if reread and d:
                reread[0](d, os.path.join(ROOT, 'legacy/data/screenshots', p), reread[1])
        o, t, bad = compare(d, truth[p])
        ok += o; tot += t; n += 1; full += not bad; nothing += bad == ["nothing read"]
        per[p] = bad
        for b in bad: probs[b.split(":")[0].split(" ")[0] if ":" not in b else b.split(": ")[0].split(" ")[-1]] += 1
    return dict(photos=n, full=full, cells=ok, total=tot, nothing=nothing, probs=probs, per=per)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--engine", required=True)
    ap.add_argument("--truth", default=os.path.join(ROOT, "legacy/data/final.csv"))
    ap.add_argument("--show", type=int, default=0, help="print mismatches of the first N failing HOLDOUT photos")
    ap.add_argument("--subset-of", help="score only photos cached under this other cache dir (compare variants on the same photos)")
    ap.add_argument("--reread", action="store_true", help="second read of unread cells from image crops (needs the engine's own virtualenv python)")
    ap.add_argument("--digits", action="store_true", help="second opinion on every cell from the trained digit model (models/digits.onnx)")
    ap.add_argument("--no-learn", action="store_true", help="do not use known names/bots from the truth")
    a = ap.parse_args()
    truth = load_truth(a.truth)
    dev, hold = split(list(truth))
    names, bots = learn(truth, dev)
    cache = os.path.join(HERE, "..", ".cache", a.engine.split(":")[-1] if not a.engine.startswith(("ensemble:", "fill:")) else "paddleocr")
    ctx = P.Context() if a.no_learn else P.Context(known_names=list(names), bot_names=bots, human_names={n for n in names if n not in bots}, noise=learn_noise(cache, dev, names))
    print(f"learned: {len(names)} names, {len(bots)} bots, {len(ctx.noise)} noise texts")
    if a.subset_of:
        have = {f[:-5] for f in os.listdir(os.path.join(HERE, "..", ".cache", a.subset_of))}
        dev = [p for p in dev if p in have]; hold = [p for p in hold if p in have]
    rr = None
    dg = None
    if a.digits:
        from ocr_engine.digits import DigitReader
        dg = DigitReader()
    if a.reread:
        from ocr_engine.engines.registry import get_engine
        from ocr_engine.reread import reread as second_look
        rr = (second_look, get_engine(a.engine))
    for label, photos in (("dev", dev), ("holdout", hold)):
        r = run(a.engine, truth, cache, photos, ctx, rr, dg)
        print(f"{a.engine:9s} {label:7s} photos {r['photos']:3d}  fully correct {r['full']:3d} ({100*r['full']/max(r['photos'],1):.0f}%)  "
              f"cells {r['cells']}/{r['total']} = {100*r['cells']/max(r['total'],1):.1f}%  nothing read {r['nothing']}")
        if label == "holdout":
            print("  problem kinds:", dict(r["probs"].most_common(8)))
            shown = 0
            for p, bad in r["per"].items():
                if bad and shown < a.show:
                    print("  ", p, "; ".join(bad[:6])); shown += 1


main()
