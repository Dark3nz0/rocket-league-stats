from __future__ import annotations

import os

from ..types import TextBox
from .base import OcrEngine


class PaddleEngine(OcrEngine):
    """PaddleOCR 3.x. lang es reads Spanish and English text, accents included. Models download on first use (~100 MB)."""
    name = "paddleocr"

    def __init__(self) -> None:
        os.environ.setdefault("PADDLE_PDX_DISABLE_MODEL_SOURCE_CHECK", "True")
        from paddleocr import PaddleOCR
        self._ocr = PaddleOCR(
            lang=os.environ.get("OCR_PADDLE_LANG", "es"),
            use_doc_orientation_classify=False,
            use_doc_unwarping=False,
            use_textline_orientation=False,
        )

    def read(self, image_path: str) -> list[TextBox]:
        boxes: list[TextBox] = []
        from ..preprocess import load
        img, k = load(image_path)
        for res in self._ocr.predict(img):
            for text, score, poly in zip(res["rec_texts"], res["rec_scores"], res["rec_polys"]):
                if not text.strip():
                    continue
                xs = [float(p[0]) for p in poly]
                ys = [float(p[1]) for p in poly]
                boxes.append(TextBox(text.strip(), min(xs) / k, min(ys) / k, max(xs) / k, max(ys) / k, float(score)))
        return boxes

    def read_digits(self, crop):
        if not hasattr(self, "_rec"):
            from paddleocr import TextRecognition
            self._rec = TextRecognition(model_name="PP-OCRv5_mobile_rec")
        res = self._rec.predict(crop)
        return res[0]["rec_text"] if res else None
