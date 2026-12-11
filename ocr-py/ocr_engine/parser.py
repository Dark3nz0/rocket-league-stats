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
    human_names: set = field(default_factory=set)   # when given, a name that is not one of these is a bot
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

    def is_bot(self, name: str, ai_icon: bool = False) -> bool:
        if ai_icon:
            return True
        key = fold(name)
        if key in {fold(b) for b in self.bot_names}:
            return True
        if self.human_names:
            return key not in {fold(h) for h in self.human_names}
        return key in BOT_NAMES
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


_DIGIT_FIX = str.maketrans({"O": "0", "o": "0", "Q": "0", "D": "0", "I": "1", "l": "1", "i": "1", "|": "1", "!": "1",
                            "S": "5", "s": "5", "B": "8", "Z": "2", "z": "2", "g": "9"})


def _to_int(s: str):
    """Digits as OCR returns them: letters that look like digits (l, I, O, S...) are read as digits. None when not a number."""
    t = s.strip().translate(_DIGIT_FIX)
    return int(t) if re.fullmatch(r"\d{1,4}", t) and len(s.strip()) <= 4 else None


def _is_int(s: str) -> bool:
    return _to_int(s) is not None


def _close(t: str, words, cutoff: float) -> bool:
    return any(t == w or (len(t) >= 4 and (difflib.SequenceMatcher(None, t, w).ratio() >= cutoff or (len(w) >= 4 and (t.endswith(w) or t.startswith(w)))))
               for w in words)


def _col_of(text: str):
    t = _norm(text)
    for col, words in COLUMNS.items():
        if _close(t, words, 0.8):
            return col
    return None


def _team_of(text: str):
    t = _norm(text)
    for side, words in TEAMS.items():
        if _close(t, words, 0.75):
            return side
    return None


def _find_headers(boxes: list[TextBox]) -> list[dict]:
    """A header is a line of column titles. Its team word (AZUL / NARANJA / BLUE / ORANGE) sits just left of the titles, but
    OCR sometimes misses or glues it to a name ("NARANJAVICTH"); then the side is the opposite of the other header's."""
    titles = sorted((c for c in boxes if _col_of(c.text)), key=lambda c: c.cy)
    groups: list[list[TextBox]] = []
    for c in titles:
        if groups and abs(c.cy - groups[-1][-1].cy) < 18:
            groups[-1].append(c)
        else:
            groups.append([c])
    headers = []
    for g in groups:
        cols = {}
        for c in g:
            cols.setdefault(_col_of(c.text), c.cx)
        left = min(c.x0 for c in g)
        cy = sum(c.cy for c in g) / len(g)
        word = None
        for w in boxes:
            if _team_of(w.text) and w.x1 <= left + 6 and abs(w.cy - cy) < 40 and (word is None or abs(w.cy - cy) < abs(word.cy - cy)):
                word = w
        if len(cols) < 3 and not word:
            continue
        box = word or TextBox("?", left - 190, g[0].y0, left - 30, g[0].y1)
        headers.append({"side": _team_of(word.text) if word else None, "box": box, "cols": cols if len(cols) >= 2 else {}})
    # a team word with no readable titles at all: take the columns from where the numbers sit
    for w in boxes:
        side = _team_of(w.text)
        if side and not any(h["box"] is w for h in headers) and not any(abs(h["box"].cy - w.cy) < 30 for h in headers):
            guess = _columns_from_numbers(w, boxes)
            if guess:
                headers.append({"side": side, "box": w, "cols": guess})
    headers.sort(key=lambda h: h["box"].cy)
    known = {h["side"] for h in headers if h["side"]}
    for h in headers:
        if h["side"] is None:
            rest = {"BLUE", "ORANGE"} - known
            h["side"] = rest.pop() if len(rest) == 1 else None
    return [h for h in headers if h["side"] and h["cols"]]


def _title_lines(boxes: list[TextBox]) -> list[list[TextBox]]:
    titles = sorted((c for c in boxes if _col_of(c.text)), key=lambda c: c.cy)
    groups: list[list[TextBox]] = []
    for c in titles:
        if groups and abs(c.cy - groups[-1][-1].cy) < 30:
            groups[-1].append(c)
        else:
            groups.append([c])
    return [g for g in groups if len({_col_of(c.text) for c in g}) >= 3]


def _fit(pts):
    """Least squares y = a + k x over (x, y) points -> (k, a)."""
    n = len(pts)
    mx = sum(x for x, _ in pts) / n; my = sum(y for _, y in pts) / n
    den = sum((x - mx) ** 2 for x, _ in pts)
    k = sum((x - mx) * (y - my) for x, y in pts) / den if den else 0.0
    return k, my - k * mx


def _rectify(boxes: list[TextBox]):
    """Undo the tilt of a photographed screen: the median slope of the header lines (y per pixel of x) is removed from every box.
    Tested and rejected (round 13): interpolating the slope between headers (a keystone model) and leaning the columns by the
    same title seen in two headers. Both lowered accuracy because five title points per line give a noisy slope."""
    lines = _title_lines(boxes)
    if not lines:
        return boxes, 0.0
    slopes = sorted(_fit([(c.cx, c.cy) for c in g])[0] for g in lines)
    k = slopes[len(slopes) // 2]
    if abs(k) < 0.004:
        return boxes, 0.0
    return [TextBox(b.text, b.x0, b.y0 - k * b.cx, b.x1, b.y1 - k * b.cx, b.confidence) for b in boxes], k


def parse(boxes: list[TextBox], ctx: Context | None = None) -> dict:
    ctx = ctx or Context()
    boxes, tilt = _rectify(boxes)
    clean = [b for b in boxes if not ctx.noise or not ctx.is_noise(b.text)]   # for names only: titles/UI text are not players
    # header lines: a team word plus column titles on the same line
    headers = _find_headers(boxes)
    if not headers:
        return {}
    headers.sort(key=lambda h: h["box"].cy)
    _fill_columns(headers)
    headers = [h for h in headers if len(h["cols"]) == len(COLUMNS)]
    if not headers:
        return {}

    players = []
    scores = {"BLUE": 0, "ORANGE": 0}
    big: dict = {}   # the big team score as read, when readable
    for i, h in enumerate(headers):
        b = h["box"]
        # team score: the big number just left of the team name
        # the big stylised digit is often read with junk attached ("2A"), so only its leading digits are used
        near = [c for c in boxes if re.match(r"\d{1,2}", c.text.strip()) and c.x1 <= b.x0 + 2 and b.x0 - c.x1 < 90
                and abs(c.cy - b.cy) < 40 and (c.height > 1.1 * b.height or _is_int(c.text))]
        read = None
        m = re.match(r"\s*(\d{1,2})\s*[A-Za-z]", b.text)          # "2 AZUL": the digit glued to the team word
        if m:
            read = int(m.group(1))
        elif near:
            read = int(re.match(r"\d{1,2}", max(near, key=lambda c: c.x1).text.strip()).group())
        if read is not None:
            big[h["side"]] = read
        y_end = headers[i + 1]["box"].cy - 5 if i + 1 < len(headers) else float("inf")
        pts_x = h["cols"].get("points")
        if pts_x is None:
            continue
        tol = _col_tolerance(h["cols"])
        anchors = sorted((c for c in boxes if _is_int(c.text) and abs(c.cx - pts_x) < tol and b.cy + 10 < c.cy < y_end),
                         key=lambda c: c.cy)
        names_x_max = min(h["cols"].values()) - tol
        for a in anchors:
            row = {"side": h["side"], "points": _to_int(a.text), "at": {"points": (round(a.cx, 1), round(a.cy + tilt * a.cx, 1))}}
            for col, x in h["cols"].items():
                if col == "points":
                    continue
                hit = [c for c in boxes if _is_int(c.text) and abs(c.cx - x) < tol * 0.7 and abs(c.cy - a.cy) < max(12, a.height * 0.9)]
                best = min(hit, key=lambda c: abs(c.cy - a.cy)) if hit else None
                row[col] = _to_int(best.text) if best else 0
                row["at"][col] = (round(best.cx, 1), round(best.cy + tilt * best.cx, 1)) if best else (round(x, 1), round(a.cy + tilt * x, 1))
                if not hit:
                    # shown as 0, but the engine never saw a digit here; where to look on the ORIGINAL photo, for a second read
                    row.setdefault("unread", {})[col] = (round(x, 1), round(a.cy + tilt * x, 1))
            name, has_sub, ai = _name_for(clean, a, names_x_max, b.x0 - 30, anchors, ctx)
            row["playerName"] = name
            row["bot"] = ctx.is_bot(name, ai)
            row["_anchor"] = a
            players.append(row)

    if not players:
        return {}
    # team score = goals of its rows (true in all labeled photos); the big stylised digit is too unreliable to read
    # The big digit counts only when it is plausible: own goals add to a team's score, so it is never below the goals of its rows
    # and rarely more than a few above.
    for side in scores:
        g = sum(p.get("goals", 0) for p in players if p["side"] == side)
        scores[side] = big[side] if side in big and g <= big[side] <= g + 3 else g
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
    return {"mode": mode, "blueScore": scores["BLUE"], "orangeScore": scores["ORANGE"], "winner": winner, "tilt": round(tilt, 4), "ownGoalMentioned": any(re.search(r"propia|own ?goal", b.text, re.I) for b in boxes), "players": players}


def _columns_from_numbers(team: TextBox, boxes: list[TextBox]) -> dict:
    """Column order never changes (points, goals, assists, saves, shots, ping), so when the titles are unreadable the columns
    are the x-clusters of the numbers right of the team name and below it. Needs the five columns to be visible."""
    nums = [c for c in boxes if _is_int(c.text) and c.x0 > team.x1 + 40 and 0 < c.cy - team.cy < 230]
    if len(nums) < 8:
        return {}
    xs = sorted(c.cx for c in nums)
    clusters, cur = [], [xs[0]]
    for x in xs[1:]:
        if x - cur[-1] > 14:
            clusters.append(cur); cur = [x]
        else:
            cur.append(x)
    clusters.append(cur)
    clusters = [c for c in clusters if len(c) >= 2]
    if len(clusters) < 5:
        return {}
    centers = [sum(c) / len(c) for c in clusters][:5]
    return dict(zip(COLUMNS, centers))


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


def _name_for(boxes, anchor, x_max, x_min, anchors, ctx):
    """Name = the real text left of the numbers on the anchor's line (icons like "AI" or a glyph are not names);
    has_sub = a second text line right under it; ai = the AI icon text was seen on the line (a bot)."""
    line = [c for c in boxes if x_min < c.x0 and c.x1 < x_max and abs(c.cy - anchor.cy) < max(14, anchor.height * 1.1) and not re.fullmatch(r"\d+", c.text.strip())]
    if not line:
        return "", False, False
    ai = any(_norm(c.text) == "AI" for c in line)
    words = [c for c in line if len(re.sub(r"[^A-Za-z0-9]", "", c.text)) >= 3 or ctx.snap(c.text) != c.text]
    if not words:
        return "", False, ai
    known = [c for c in words if ctx.snap(c.text) != c.text or fold(c.text) in {fold(n) for n in ctx.known_names}]
    name_box = min(known or words, key=lambda c: (abs(c.cy - anchor.cy), -c.height))
    nxt = min((a.cy for a in anchors if a.cy > anchor.cy), default=anchor.cy + 60)
    sub = [c for c in boxes if c is not name_box and x_min < c.x0 and c.x1 < x_max and abs(c.x0 - name_box.x0) < 30
           and name_box.cy + 3 < c.cy < nxt - 6 and c.cy - name_box.cy < 28]
    raw = re.sub(r"^\s*\[[^\]]*\]\s*", "", name_box.text).strip()
    return ctx.snap(raw), bool(sub), ai
