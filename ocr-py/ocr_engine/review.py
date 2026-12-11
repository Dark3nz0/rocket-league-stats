"""Does this reading need a person (or another reader) to look at it? Cheap checks on a parsed and verified draft; no ground truth.
Every flag is a reason the numbers may be wrong. A draft with no flags is "clean"."""
from __future__ import annotations

from .scoring import fold


def review_flags(draft: dict, known_names=(), low_conf: float = 0.9) -> list[str]:
    flags: list[str] = []
    players = draft.get("players") or []
    if not players:
        return ["nothing read"]
    sides = {s: sum(1 for p in players if p["side"].upper() == s) for s in ("BLUE", "ORANGE")}
    if draft.get("mode") is None or sides["BLUE"] != sides["ORANGE"]:
        flags.append(f"team sizes {sides['BLUE']} vs {sides['ORANGE']}")
    if sum(len(p.get("unread") or {}) for p in players):
        flags.append("cells never read")
    if draft.get("ownGoalMentioned"):
        flags.append("an own goal is mentioned: the team score may be higher than the goals of its rows")
    if abs(draft.get("tilt") or 0) > 0.05:
        flags.append(f"strongly tilted photo ({draft['tilt']})")
    known = {fold(n) for n in known_names}
    for p in players:
        if known and not p.get("bot") and fold(p["playerName"]) not in known:
            flags.append(f"unknown name {p['playerName']}")
    if draft.get("lowConfidenceCells"):
        flags.append(f"{draft['lowConfidenceCells']} cells the digit model is unsure about")
    if draft.get("disagreements"):
        flags.append(f"{draft['disagreements']} cells where the digit model disagreed with the engine")
    return flags
