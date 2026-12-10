"""Optional image preparation shared by every engine. Settings come from the environment so a variant can be cached under its own name:
  OCR_UPSCALE=2     enlarge the photo (small digits are the usual miss; boxes are scaled back to the original pixels)
  OCR_CLAHE=1       local contrast (helps glare and dark rows)
Photos are 800x600, so the digits are only about 10 px tall."""
from __future__ import annotations

import os


def settings() -> tuple[float, bool]:
    return float(os.environ.get("OCR_UPSCALE", "1")), os.environ.get("OCR_CLAHE", "0") == "1"


def load(image_path: str):
    """-> (BGR image array, scale). Boxes found on the array must be divided by scale."""
    import cv2
    img = cv2.imread(image_path)
    scale, clahe = settings()
    if clahe:
        lab = cv2.cvtColor(img, cv2.COLOR_BGR2LAB)
        l, a, b = cv2.split(lab)
        l = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8)).apply(l)
        img = cv2.cvtColor(cv2.merge((l, a, b)), cv2.COLOR_LAB2BGR)
    if scale != 1:
        img = cv2.resize(img, None, fx=scale, fy=scale, interpolation=cv2.INTER_CUBIC)
    return img, scale
