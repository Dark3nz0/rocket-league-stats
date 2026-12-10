"""python -m ocr_engine.cli photo.jpg [--engine NAME]  ->  draft JSON on stdout (same shape as the backend draft)."""
from __future__ import annotations

import argparse
import json

from .engines.registry import get_engine
from .parser import parse


def read_photo(path: str, engine=None, reread: bool = True, fallbacks=(), digits=None) -> dict:
    """fallbacks: other engines (installed in the same environment) used only for cells the main engine never saw (C-17)."""
    engine = engine or get_engine()
    draft = parse(engine.read(path))
    if draft and fallbacks:
        from .ensemble import fill_unread
        fill_unread(draft, [parse(fb.read(path)) for fb in fallbacks])
    if draft and digits is not None:
        from .digits import verify
        verify(draft, path, digits)          # C-19: second opinion on every cell from the model trained on this game's font
    if reread and draft:
        from .reread import reread as second_look
        second_look(draft, path, engine)
    return draft


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("photo", nargs="+")
    ap.add_argument("--engine")
    ap.add_argument("--no-digits", action="store_true", help="skip the digit model second opinion (models/digits.onnx)")
    ap.add_argument("--fallback", action="append", default=[], help="another engine to fill cells the main one never saw (needs it installed in the same environment)")
    a = ap.parse_args()
    engine = get_engine(a.engine)
    fallbacks = [get_engine(n) for n in a.fallback]
    digits = None
    if not a.no_digits:
        try:
            from .digits import DigitReader
            digits = DigitReader()
        except ImportError:
            pass                              # onnxruntime not installed: run without the digit model
    out = {p: read_photo(p, engine, fallbacks=fallbacks, digits=digits) for p in a.photo}
    print(json.dumps(out if len(out) > 1 else next(iter(out.values())), ensure_ascii=False))


if __name__ == "__main__":
    main()
