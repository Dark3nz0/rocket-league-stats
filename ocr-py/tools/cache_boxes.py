"""Run one engine over photos once and save its raw text boxes, so the parser can be tuned in seconds without re-running OCR.
  python tools/cache_boxes.py --engine paddleocr --out .cache/paddleocr [--limit N]
Resumable: photos already cached are skipped."""
from __future__ import annotations

import argparse
import json
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from ocr_engine.engines.registry import get_engine  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--engine", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--shots-dir", default=os.path.join(ROOT, "legacy/data/screenshots"))
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--every", type=int, default=1, help="only every Nth photo (a spread-out sample for quick experiments)")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    engine = get_engine(a.engine)
    names = sorted(os.listdir(a.shots_dir))[:: a.every][: a.limit or None]
    t0 = time.time(); done = 0
    for n in names:
        dst = os.path.join(a.out, n + ".json")
        if os.path.exists(dst) or not n.lower().endswith(".jpg"):
            continue
        boxes = engine.read(os.path.join(a.shots_dir, n))
        json.dump([b.__dict__ for b in boxes], open(dst, "w"), ensure_ascii=False)
        done += 1
        if done % 20 == 0:
            print(f"{done} photos, {time.time() - t0:.0f}s", flush=True)
    print(f"done: {done} new photos in {time.time() - t0:.0f}s ({a.engine})", flush=True)


if __name__ == "__main__":
    main()
