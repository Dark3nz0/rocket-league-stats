"""Digit-only recogniser trained on this game's scoreboard cells (finetune/train_digits.py, exported to models/digits.onnx).
Reads one cell crop (see cells.crop) and returns the digits with a confidence. Needs only onnxruntime + opencv + numpy."""
from __future__ import annotations

import os

import numpy as np

CHARS = "0123456789"
MODEL = os.path.join(os.path.dirname(__file__), "..", "models", "digits.onnx")


class DigitReader:
    def __init__(self, path: str = MODEL) -> None:
        import onnxruntime as ort
        self._s = ort.InferenceSession(path, providers=["CPUExecutionProvider"])

    def read(self, crop) -> tuple[str, float]:
        """-> (digits, confidence). Confidence = the weakest emitted digit's probability; ("", 0.0) when nothing was read."""
        import cv2
        g = cv2.resize(cv2.cvtColor(crop, cv2.COLOR_BGR2GRAY), (96, 32), interpolation=cv2.INTER_AREA).astype(np.float32) / 255.0
        logits = self._s.run(None, {"x": g[None, None]})[0][0]                    # T, classes
        e = np.exp(logits - logits.max(-1, keepdims=True)); p = e / e.sum(-1, keepdims=True)
        out, conf, prev = [], [], 0
        for t, k in enumerate(p.argmax(-1)):
            if k != prev and k != 0:
                out.append(CHARS[k - 1]); conf.append(float(p[t, k]))
            prev = k
        return ("".join(out), min(conf)) if out else ("", 0.0)


def verify(draft: dict, image_path: str, reader: DigitReader, min_conf: float = 0.9, fill_conf: float = 0.5, unsure_conf: float = 0.5) -> dict:
    """Second opinion on every cell of a parsed draft. Unread cells are filled when the digit model is at least `fill_conf` sure;
    a cell the OCR engine did read is replaced only when the digit model disagrees AND is at least `min_conf` sure."""
    import cv2
    from .cells import crop
    img = cv2.imread(image_path)
    changed = filled = unsure = 0
    for row in draft.get("players", []):
        unread = row.get("unread") or {}
        for col, at in (row.get("at") or {}).items():
            c = crop(img, *at)
            if c is None:
                continue
            text, conf = reader.read(c)
            if not text.isdigit():
                unsure += 1
                continue
            if conf < unsure_conf and col not in unread:
                unsure += 1
            if col in unread:
                if conf >= fill_conf:
                    row[col] = int(text); del unread[col]; filled += 1
            elif int(text) != row.get(col) and conf >= min_conf:
                row[col] = int(text); changed += 1
    draft["lowConfidenceCells"] = unsure          # cells the digit model could not read or is unsure about
    draft["disagreements"] = changed
    return {"changed": changed, "filled": filled}
