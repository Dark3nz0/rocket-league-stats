from __future__ import annotations

import os

from ..types import TextBox
from .base import OcrEngine


class EasyEngine(OcrEngine):
    """EasyOCR (PyTorch). English + Spanish recogniser; models download on first use. CPU unless a GPU is found."""
    name = "easyocr"

    def __init__(self) -> None:
        import easyocr
        langs = os.environ.get("OCR_EASY_LANGS", "en,es").split(",")
        self._reader = easyocr.Reader(langs, gpu=False, verbose=False)

    def read(self, image_path: str) -> list[TextBox]:
        boxes: list[TextBox] = []
        for poly, text, score in self._reader.readtext(image_path):
            if not text.strip():
                continue
            xs = [float(p[0]) for p in poly]
            ys = [float(p[1]) for p in poly]
            boxes.append(TextBox(text.strip(), min(xs), min(ys), max(xs), max(ys), float(score)))
        return boxes
