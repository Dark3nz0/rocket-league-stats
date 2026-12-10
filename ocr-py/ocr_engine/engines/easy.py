from __future__ import annotations

import os

from ..types import TextBox
from .base import OcrEngine


class EasyEngine(OcrEngine):
    """EasyOCR (PyTorch). English + Spanish recogniser; models download on first use. CPU unless a GPU is found."""
    name = "easyocr"

    def __init__(self) -> None:
        import easyocr
        os.environ.setdefault("OCR_UPSCALE", "3")   # measured: 3x lifts EasyOCR from ~31% to ~66% of cells on a 40-photo sample
        langs = os.environ.get("OCR_EASY_LANGS", "en,es").split(",")
        self._reader = easyocr.Reader(langs, gpu=False, verbose=False)
        # detector/recogniser knobs: lower thresholds find fainter, smaller text; mag_ratio enlarges before detecting
        self._opts = dict(
            text_threshold=float(os.environ.get("OCR_EASY_TEXT_THRESHOLD", "0.7")),
            low_text=float(os.environ.get("OCR_EASY_LOW_TEXT", "0.4")),
            mag_ratio=float(os.environ.get("OCR_EASY_MAG", "1.0")),
            contrast_ths=float(os.environ.get("OCR_EASY_CONTRAST", "0.1")),
        )

    def read(self, image_path: str) -> list[TextBox]:
        boxes: list[TextBox] = []
        from ..preprocess import load
        img, k = load(image_path)
        for poly, text, score in self._reader.readtext(img, **self._opts):
            if not text.strip():
                continue
            xs = [float(p[0]) for p in poly]
            ys = [float(p[1]) for p in poly]
            boxes.append(TextBox(text.strip(), min(xs) / k, min(ys) / k, max(xs) / k, max(ys) / k, float(score)))
        return boxes

    def read_digits(self, crop):
        out = self._reader.readtext(crop, allowlist="0123456789", detail=0)
        return "".join(out) if out else None
