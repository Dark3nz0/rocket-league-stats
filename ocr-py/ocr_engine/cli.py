"""python -m ocr_engine.cli photo.jpg [--engine NAME]  ->  draft JSON on stdout (same shape as the backend draft)."""
from __future__ import annotations

import argparse
import json

from .engines.registry import get_engine
from .parser import parse


def read_photo(path: str, engine=None, reread: bool = True) -> dict:
    engine = engine or get_engine()
    draft = parse(engine.read(path))
    if reread and draft:
        from .reread import reread as second_look
        second_look(draft, path, engine)
    return draft


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("photo", nargs="+")
    ap.add_argument("--engine")
    a = ap.parse_args()
    engine = get_engine(a.engine)
    out = {p: read_photo(p, engine) for p in a.photo}
    print(json.dumps(out if len(out) > 1 else next(iter(out.values())), ensure_ascii=False))


if __name__ == "__main__":
    main()
