from __future__ import annotations

import os
from pathlib import Path

from ..types import TextBox
from .rapid import RapidEngine

MODELS = Path(os.environ.get("OCR_ONNX_DIR") or Path(__file__).resolve().parents[2] / "models" / "onnx")


class PaddleOnnxEngine(RapidEngine):
    """The PaddleOCR models exported to ONNX (tools/export_paddle_onnx.py) and run by onnxruntime through RapidOCR's pipeline.
    Same accuracy goal as the paddleocr engine without Paddle, so it runs in the Linux arm64 Docker image."""
    name = "paddle_onnx"

    def __init__(self) -> None:
        from rapidocr_onnxruntime import RapidOCR
        for f in ("det.onnx", "rec.onnx", "rec_keys.txt"):
            if not (MODELS / f).exists():
                raise FileNotFoundError(f"{MODELS / f} missing: run tools/export_paddle_onnx.py")
        self._ocr = RapidOCR(det_model_path=str(MODELS / "det.onnx"), rec_model_path=str(MODELS / "rec.onnx"),
                             rec_keys_path=str(MODELS / "rec_keys.txt"))
