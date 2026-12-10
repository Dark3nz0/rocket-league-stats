"""Crop-level accuracy of a recogniser on the held-out cells: python tools/eval_recognizer.py [--model-dir DIR] [--model-name NAME]"""
import argparse, os, sys, time
os.environ.setdefault("PADDLE_PDX_DISABLE_MODEL_SOURCE_CHECK", "True")
import cv2
from paddleocr import TextRecognition

HERE = os.path.dirname(os.path.abspath(__file__))
ap = argparse.ArgumentParser()
ap.add_argument("--model-name", default="PP-OCRv5_mobile_rec")
ap.add_argument("--model-dir")
ap.add_argument("--split", default="val")
ap.add_argument("--limit", type=int, default=0)
a = ap.parse_args()
m = TextRecognition(model_name=a.model_name, model_dir=a.model_dir) if a.model_dir else TextRecognition(model_name=a.model_name)
base = os.path.join(HERE, "..", ".cache", "cells", a.split)
rows = [l.rstrip("\n").split("\t") for l in open(os.path.join(base, "label.txt"), encoding="utf-8") if l.strip()]
rows = rows[: a.limit or None]
ok = 0; bad = []; t0 = time.time()
for rel, label in rows:
    img = cv2.imread(os.path.join(base, rel))
    out = m.predict(img)
    text = (out[0]["rec_text"] if out else "").strip()
    if text == label: ok += 1
    elif len(bad) < 8: bad.append((rel.split("/")[-1], label, text))
print(f"{a.model_dir or a.model_name}: {ok}/{len(rows)} = {100*ok/len(rows):.1f}% exact, {time.time()-t0:.0f}s")
for b in bad: print("  miss", b)
