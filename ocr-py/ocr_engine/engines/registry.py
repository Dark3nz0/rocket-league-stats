from __future__ import annotations
import importlib
import os

from .base import OcrEngine

# name -> "module:Class". Imported lazily so an engine's heavy dependency is only needed when it is selected.
ENGINES = {
    "paddleocr": "ocr_engine.engines.paddle:PaddleEngine",
    "rapidocr": "ocr_engine.engines.rapid:RapidEngine",
    "paddle_onnx": "ocr_engine.engines.paddle_onnx:PaddleOnnxEngine",
    "easyocr": "ocr_engine.engines.easy:EasyEngine",
}


def get_engine(name: str | None = None) -> OcrEngine:
    name = (name or os.environ.get("OCR_ENGINE") or "paddleocr").lower()
    if name not in ENGINES:
        raise ValueError(f"unknown OCR engine '{name}', available: {', '.join(sorted(ENGINES))}")
    module, cls = ENGINES[name].split(":")
    return getattr(importlib.import_module(module), cls)()
