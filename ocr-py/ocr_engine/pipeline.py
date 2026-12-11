"""The whole reader in one object: engine -> parser -> digit model -> review flags. Used by the service and the CLI."""
from __future__ import annotations

import json
import os
import tempfile

from . import parser as P
from .digits import DigitReader, verify
from .engines.registry import get_engine
from .review import review_flags

CONTEXT = os.path.join(os.path.dirname(__file__), "..", "data", "context.json")


def load_context(path: str = CONTEXT) -> P.Context:
    d = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
    return P.Context(known_names=d.get("humans", []) + d.get("bots", []), bot_names=set(d.get("bots", [])),
                     human_names=set(d.get("humans", [])), noise=d.get("noise", []))


class Reader:
    def __init__(self, engine_name: str | None = None) -> None:
        self.engine = get_engine(engine_name)
        self.ctx = load_context()
        try:
            self.digits = DigitReader()
        except Exception:                      # onnxruntime or the model file missing: run without the second opinion
            self.digits = None

    def read_bytes(self, data: bytes, suffix: str = ".jpg") -> dict:
        """-> {"draft": {...backend draft shape...} | None, "flags": [...], "engine": name}. flags empty = nothing suspicious."""
        with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as f:
            f.write(data)
            path = f.name
        try:
            return self.read_path(path)
        finally:
            os.unlink(path)

    def read_path(self, path: str) -> dict:
        draft = P.parse(self.engine.read(path), self.ctx)
        if draft and self.digits is not None:
            verify(draft, path, self.digits)
        flags = review_flags(draft, self.ctx.known_names) if draft else ["nothing read"]
        if not draft:
            return {"draft": None, "flags": flags, "engine": self.engine.name}
        clean = {
            "mode": draft.get("mode"), "blueScore": draft["blueScore"], "orangeScore": draft["orangeScore"], "wentOvertime": None,
            "players": [{k: p[k] for k in ("playerName", "side", "points", "goals", "assists", "saves", "shots", "mvp", "bot")}
                        for p in draft["players"]],
        }
        return {"draft": clean, "flags": flags, "engine": self.engine.name}
