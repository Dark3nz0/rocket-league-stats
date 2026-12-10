from __future__ import annotations

from ..types import TextBox
from .base import OcrEngine


class RapidEngine(OcrEngine):
    """RapidOCR: PaddleOCR models through ONNX Runtime. Small install (~100 MB, no PyTorch or Paddle), fast on CPU."""
    name = "rapidocr"

    def __init__(self) -> None:
        from rapidocr_onnxruntime import RapidOCR
        self._ocr = RapidOCR()

    def read(self, image_path: str) -> list[TextBox]:
        from ..preprocess import load
        img, k = load(image_path)
        result, _ = self._ocr(img)
        boxes: list[TextBox] = []
        for poly, text, score in result or []:
            if not text.strip():
                continue
            xs = [float(p[0]) for p in poly]
            ys = [float(p[1]) for p in poly]
            boxes.append(TextBox(text.strip(), min(xs) / k, min(ys) / k, max(xs) / k, max(ys) / k, float(score)))
        return boxes

    def read_digits(self, crop):
        result, _ = self._ocr(crop, use_det=False, use_cls=False, use_rec=True)
        return result[0][0] if result else None
