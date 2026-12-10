"""Scoreboard text boxes -> draft. Knows Rocket League layouts, knows nothing about OCR libraries.

Layout facts used: each team has a header line (team name + column titles) with the team score printed big just left of
the team name; player rows follow, each with the numbers under the column titles. Column positions are taken from the
nearest header above the row, so a tilted photo still lines up. English and Spanish titles are both understood.
Not readable from text: the MVP star and the AI icon, so MVP is inferred (top points of the winning team) and a row
with no subtitle line under the name is a bot (human rows have one, e.g. "PASSENGER PRINCESS").
"""
from __future__ import annotations

import difflib
import os
import re
from dataclasses import dataclass, field

from .scoring import fold
from .types import TextBox

def _load_bot_names():
    path = os.path.join(os.path.dirname(__file__), "bot_names.txt")
    return {re.sub(r"[^a-z0-9]", "", ln.strip().lower()) for ln in open(path, encoding="utf-8") if ln.strip() and not ln.startswith("#")}

BOT_NAMES = _load_bot_names()


@dataclass
class Context:
    """What the parser may know beyond the image: names seen before (snap OCR spellings to them) and AI bot names."""
    known_names: list = field(default_factory=list)
    bot_names: set = field(default_factory=set)
    noise: list = field(default_factory=list)   # texts that are never a player (titles under names, UI labels), learned from many photos

    def is_noise(self, text: str) -> bool:
        key = fold(text)
        if not key or self.snap(text) != text:      # looks like a known player name: never noise
            return False
        return any(key == n or difflib.SequenceMatcher(None, key, n).ratio() >= 0.88 for n in self.noise)

    def snap(self, raw: str) -> str:
        """Closest known name when it is clearly the same word (OCR confuses i/l/1 and 0/O); otherwise the raw text."""
        key = fold(raw)
        if not key or not self.known_names:
            return raw
        best, score = raw, 0.0
        for k in self.known_names:
            r = difflib.SequenceMatcher(None, key, fold(k)).ratio()
            if r > score:
                best, score = k, r
        return best if score >= 0.8 else raw

    def is_bot(self, name: str) -> bool:
        return fold(name) in {fold(b) for b in self.bot_names} if self.bot_names else fold(name) in BOT_NAMES
WINNER_WORDS = ("GANADOR", "WINNER")

COLUMNS = {
    "points": ("PUNTAJE", "SCORE", "PUNTOS", "PUNTUACION"),
    "goals": ("GOLES", "GOALS"),
    "assists": ("ASISTENCIAS", "ASSISTS"),
    "saves": ("PARADAS", "SALVADAS", "SAVES"),
    "shots": ("TIROS", "SHOTS"),
}
TEAMS = {"BLUE": ("AZUL", "BLUE"), "ORANGE": ("NARANJA", "ORANGE")}


def _norm(s: str) -> str:
    return re.sub(r"[^A-Z]", "", s.upper().replace("Í", "I").replace("Ó", "O").replace("Ú", "U"))


def _is_int(s: str) -> bool:
    return bool(re.fullmatch(r"\d{1,4}", s.strip()))


def _col_of(text: str):
    t = _norm(text)
    for col, words in COLUMNS.items():
        if t in words:
            return col
    return None


def _team_of(text: str):
    t = _norm(text)
    for side, words in TEAMS.items():
        if t in words:
            return side
    return None


def parse(boxes: list[TextBox], ctx: Context | None = None) -> dict:
    ctx = ctx or Context()
    clean = [b for b in boxes if not ctx.noise or not ctx.is_noise(b.text)]   # for names only: titles/UI text are not players
    # header lines: a team word plus column titles on the same line
    headers = []
    for b in boxes:
        side = _team_of(b.text)
        if not side:
            continue
        cols = {}
        for c in boxes:
            col = _col_of(c.text)
            if col and abs(c.cy - b.cy) < max(14, b.height) and c.x0 > b.x1:
                cols[col] = c.cx
        if len(cols) >= 2:
            headers.append({"side": side, "box": b, "cols": cols})
    if not headers:
        return {}
    headers.sort(key=lambda h: h["box"].cy)
    _fill_columns(headers)
    headers = [h for h in headers if len(h["cols"]) == len(COLUMNS)]
    if not headers:
        return {}

    players = []
    scores = {"BLUE": 0, "ORANGE": 0}
    for i, h in enumerate(headers):
        b = h["box"]
        # team score: the big number just left of the team name
        # the big stylised digit is often read with junk attached ("2A"), so only its leading digits are used
        near = [c for c in boxes if re.match(r"\d{1,2}", c.text.strip()) and c.x1 <= b.x0 + 2 and b.x0 - c.x1 < 90
                and abs(c.cy - b.cy) < 40 and (c.height > 1.1 * b.height or _is_int(c.text))]
        if near:
            scores[h["side"]] = int(re.match(r"\d{1,2}", max(near, key=lambda c: c.x1).text.strip()).group())
        y_end = headers[i + 1]["box"].cy - 5 if i + 1 < len(headers) else float("inf")
        pts_x = h["cols"].get("points")
        if pts_x is None:
            continue
        tol = _col_tolerance(h["cols"])
        anchors = sorted((c for c in boxes if _is_int(c.text) and abs(c.cx - pts_x) < tol and b.cy + 10 < c.cy < y_end),
                         key=lambda c: c.cy)
        names_x_max = min(h["cols"].values()) - tol
        for a in anchors:
            row = {"side": h["side"], "points": int(a.text)}
            for col, x in h["cols"].items():
                if col == "points":
                    continue
                hit = [c for c in boxes if _is_int(c.text) and abs(c.cx - x) < tol * 0.7 and abs(c.cy - a.cy) < max(12, a.height * 0.9)]
                row[col] = int(min(hit, key=lambda c: abs(c.cy - a.cy)).text) if hit else 0
            name, has_sub = _name_for(clean, a, names_x_max, b.x0 - 30, anchors)
            name = ctx.snap(name)
            row["playerName"] = name
            row["bot"] = ctx.is_bot(name)
            row["_anchor"] = a
            players.append(row)

    if not players:
        return {}
    # team score = goals of its rows (true in all labeled photos); the big stylised digit is too unreliable to read
    for side in scores:
        scores[side] = sum(p.get("goals", 0) for p in players if p["side"] == side)
    winner = None
    for h in headers:   # the label GANADOR/WINNER sits just above the winning team's header
        b = h["box"]
        if any(_norm(c.text) in WINNER_WORDS and 0 < b.cy - c.cy < 45 and abs(c.x0 - b.x0) < 60 for c in boxes):
            winner = h["side"]
    if winner is None:
        winner = "BLUE" if scores["BLUE"] > scores["ORANGE"] else "ORANGE" if scores["ORANGE"] > scores["BLUE"] else None
    if winner:
        top = max((p for p in players if p["side"] == winner), key=lambda p: p["points"], default=None)
    else:
        top = None
    for p in players:
        p["mvp"] = p is top
        p.pop("_anchor")
    per_side = max(sum(1 for p in players if p["side"] == s) for s in ("BLUE", "ORANGE"))
    mode = {2: "2V2", 3: "3V3", 4: "4V4"}.get(per_side)
    return {"mode": mode, "blueScore": scores["BLUE"], "orangeScore": scores["ORANGE"], "players": players}


def _fill_columns(headers: list) -> None:
    """A title the OCR missed ("GOLES" read as "6ole") is placed from another header, shifted by what the two share;
    with no header to copy from, from the usual spacing of the five columns."""
    order = list(COLUMNS)
    for h in headers:
        missing = [c for c in order if c not in h["cols"]]
        if not missing:
            continue
        for other in headers:
            if other is h:
                continue
            shared = [c for c in h["cols"] if c in other["cols"]]
            if not shared:
                continue
            shift = sum(h["cols"][c] - other["cols"][c] for c in shared) / len(shared)
            for c in missing:
                if c in other["cols"]:
                    h["cols"][c] = other["cols"][c] + shift
            missing = [c for c in order if c not in h["cols"]]
            if not missing:
                break
        if missing and len(h["cols"]) >= 2:
            # spacing from the known titles: fit x = a + b * index on what we have
            idx = [order.index(c) for c in h["cols"]]
            xs = list(h["cols"].values())
            n = len(idx); mi = sum(idx) / n; mx = sum(xs) / n
            den = sum((i - mi) ** 2 for i in idx)
            if den:
                b = sum((i - mi) * (x - mx) for i, x in zip(idx, xs)) / den
                a = mx - b * mi
                for c in missing:
                    h["cols"][c] = a + b * order.index(c)


def _col_tolerance(cols: dict) -> float:
    xs = sorted(cols.values())
    gaps = [b - a for a, b in zip(xs, xs[1:])]
    return (min(gaps) / 2) if gaps else 20


def _name_for(boxes, anchor, x_max, x_min, anchors):
    """Name = text left of the numbers on the anchor's line; has_sub = a second text line right under it."""
    line = [c for c in boxes if x_min < c.x0 and c.x1 < x_max and abs(c.cy - anchor.cy) < max(14, anchor.height * 1.1) and not _is_int(c.text)]
    if not line:
        return "", False
    # the main name is the line text closest to the anchor's own height; the subtitle sits lower and is smaller
    name_box = min(line, key=lambda c: (abs(c.cy - anchor.cy), -c.height))
    nxt = min((a.cy for a in anchors if a.cy > anchor.cy), default=anchor.cy + 60)
    sub = [c for c in boxes if c is not name_box and x_min < c.x0 and c.x1 < x_max and abs(c.x0 - name_box.x0) < 30
           and name_box.cy + 3 < c.cy < nxt - 6 and c.cy - name_box.cy < 28]
    return re.sub(r"^\s*\[[^\]]*\]\s*", "", name_box.text).strip(), bool(sub)
