"""The seam for swapping OCR libraries (strategy pattern).

An engine does one thing: turn an image into text boxes. Everything about scoreboards (rows, columns, sides,
aliases) lives in parser.py and does not know which engine ran. To add an engine: implement OcrEngine, register it
in registry.py, set OCR_ENGINE=<name>. Nothing else changes.
"""
from __future__ import annotations

from abc import ABC, abstractmethod

from ..types import TextBox


class OcrEngine(ABC):
    #: name used in OCR_ENGINE and in reports
    name: str = ""

    @abstractmethod
    def read(self, image_path: str) -> list[TextBox]:
        """Return every text box found, in any order. Must not raise for an image with no text (return [])."""

    def read_digits(self, crop) -> str | None:
        """Optional: read one small cropped cell (BGR array) as digits. Engines that cannot return None and are skipped by reread."""
        return None
