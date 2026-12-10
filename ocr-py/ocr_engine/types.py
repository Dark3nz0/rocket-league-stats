"""Plain data shared by every engine and the parser. No engine-specific types leave an engine."""
from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class TextBox:
    """One piece of text found in the image, with its rectangle in pixels."""
    text: str
    x0: float
    y0: float
    x1: float
    y1: float
    confidence: float = 1.0

    @property
    def cx(self) -> float: return (self.x0 + self.x1) / 2
    @property
    def cy(self) -> float: return (self.y0 + self.y1) / 2
    @property
    def height(self) -> float: return self.y1 - self.y0
