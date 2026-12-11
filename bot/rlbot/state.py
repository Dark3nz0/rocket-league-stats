"""Pure functions on the match body (the same JSON the API stores in a draft). No network, no Discord."""
import copy

from .i18n import side as side_word, t

STATS = {"goles": "goals", "asist": "assists", "salv": "saves", "tiros": "shots", "puntos": "points", "autogol": "ownGoals"}
SIDES = {"azul": "BLUE", "naranja": "ORANGE", "blue": "BLUE", "orange": "ORANGE"}
ALIASES = {"pp": "Pepe", "vic": "Vict0r03", "os": "Ozz"}


class StateError(Exception):
    pass


def canon(name):
    return ALIASES.get(name.lower(), name)


def blank(day):
    return {"playedOn": day, "players": []}


def normalize(p):
    """A draft from the server may carry players with only a name and side (typed roster, start screenshot): fill the numbers."""
    p.setdefault("players", [])
    p["players"] = [x for x in p["players"] if x.get("side") in ("BLUE", "ORANGE")]   # a row with no side cannot be placed; the server keeps it in the draft
    for x in p["players"]:
        for k, v in new_player(x.get("playerName", ""), x.get("side")).items():
            x.setdefault(k, v)
    return p


def side_of(word):
    s = side_word(word)
    if not s:
        raise StateError(t("side_word"))
    return s


def new_player(name, side, bot=False):
    return {"playerName": name, "side": side, "points": 0, "goals": 0, "assists": 0, "saves": 0, "shots": 0,
            "ownGoals": 0, "mvp": False, "bot": bot}


def set_side(p, side, names):
    """Replace the players of a side, keeping the stats of anyone who stays."""
    p = copy.deepcopy(p)
    keep = {x["playerName"].lower(): x for x in p["players"] if x["side"] == side and not x["bot"]}
    bots = [x for x in p["players"] if x["side"] == side and x["bot"]]     # several bots may share a name: keep every one
    others = [x for x in p["players"] if x["side"] != side]
    mine = []
    for n in names:
        n = canon(n)
        if n.lower() in {x["playerName"].lower() for x in others}:
            raise StateError(t("on_other_side", name=n))
        mine.append(keep.get(n.lower()) or new_player(n, side))
    p["players"] = others + mine + bots
    return p


def edit_side(p, side, adds, removes):
    """!azul +Hugo -Pp: add or remove people of a side without retyping the rest (bots stay)."""
    gone = {canon(r).lower() for r in removes}
    names = [x["playerName"] for x in p["players"] if x["side"] == side and not x["bot"] and x["playerName"].lower() not in gone]
    have = {n.lower() for n in names}
    for a in adds:
        a = canon(a)
        if a.lower() not in have:
            names.append(a)
            have.add(a.lower())
    return set_side(p, side, names)


def find(p, name):
    n = canon(name).lower()
    hit = [x for x in p["players"] if x["playerName"].lower() == n]
    if not hit:
        raise StateError(t("not_in_match", name=canon(name)))
    return hit[0]


def set_stat(p, name, field, value):
    p = copy.deepcopy(p)
    find(p, name)[field] = value
    return p


def set_stats(p, name, values):
    p = copy.deepcopy(p)
    x = find(p, name)
    for f, v in zip(("goals", "assists", "saves", "shots", "points"), values):
        x[f] = v
    return p


def set_mvp(p, name):
    p = copy.deepcopy(p)
    target = find(p, name)
    for x in p["players"]:
        x["mvp"] = x is target
    return p


def add_bots(p, side, n):
    p = copy.deepcopy(p)
    for _ in range(n):
        p["players"].append(new_player("Bot", side, bot=True))
    return p


def remove(p, name):
    p = copy.deepcopy(p)
    t = find(p, name)
    p["players"] = [x for x in p["players"] if x is not t]
    return p


def totals(p):
    t = {"BLUE": 0, "ORANGE": 0}
    for x in p["players"]:
        t[x["side"]] += x.get("goals", 0)
    return t


def finalize(p):
    """Fill what can be derived (scores from goals, mode, who led) and return (body, problems)."""
    p = copy.deepcopy(p)
    problems = []
    n = {s: sum(1 for x in p["players"] if x["side"] == s) for s in ("BLUE", "ORANGE")}
    if not n["BLUE"] or not n["ORANGE"]:
        problems.append(t("problem_players"))
    tot = totals(p)
    if p.get("blueScore") is None and p.get("orangeScore") is None and (tot["BLUE"] or tot["ORANGE"]):
        p["blueScore"], p["orangeScore"] = tot["BLUE"], tot["ORANGE"]
    if p.get("blueScore") is None or p.get("orangeScore") is None:
        problems.append(t("problem_score"))
    if not p.get("mode") and n["BLUE"] and n["ORANGE"]:
        big = max(n.values())
        p["mode"] = f"{big}V{big}"
    b, o = p.get("blueScore"), p.get("orangeScore")
    if b is not None and o is not None and b != o and not (p.get("blueLed") and p.get("orangeLed")):
        # no !mz typed: the match was not a mazapan, so the winner led and the loser never did
        p["blueLed"], p["orangeLed"] = (b > o), (o > b)
    return p, problems


def label(p, side):
    names = [x["playerName"] for x in p["players"] if x["side"] == side]
    given = p.get("blueTeamName" if side == "BLUE" else "orangeTeamName")
    return given or (" / ".join(names) if names else t("empty"))


def render(p):
    lines = [t("render_match", day=p.get("playedOn")) + (t("render_final") if p.get("finalMatch") else "") + (t("render_extra") if p.get("wentOvertime") else "")]
    b, o = p.get("blueScore"), p.get("orangeScore")
    lines.append(t("render_score", b="?" if b is None else b, o="?" if o is None else o) + (t("render_mode", mode=p["mode"]) if p.get("mode") else ""))
    for side, key in (("BLUE", "Side_blue"), ("ORANGE", "Side_orange")):
        lines.append(f"{t(key)}: {label(p, side)}")
        for x in p["players"]:
            if x["side"] == side:
                flags = (" MVP" if x["mvp"] else "") + (" bot" if x["bot"] else "")
                lines.append(f"  {x['playerName']}: {x['goals']}g {x['assists']}a {x['saves']}s {x['shots']}t {x['points']}pts"
                             + (f" {x['ownGoals']}og" if x["ownGoals"] else "") + flags)
    mvps = [x["playerName"] for x in p["players"] if x["mvp"]]
    lines.append(t("render_mvp", names=", ".join(mvps) if mvps else "-"))
    if b is not None and o is not None:
        for side, goals in (("BLUE", b), ("ORANGE", o)):
            mine = [x for x in p["players"] if x["side"] == side]
            name = t("side_blue" if side == "BLUE" else "side_orange")
            if goals == 0:
                lines.append(t("render_rosca", side=name))
                if mine and all(not any(x[k] for k in ("goals", "assists", "saves", "shots")) for x in mine):
                    lines.append(t("render_super", side=name))
        if p.get("blueLed") and p.get("orangeLed") and b != o:
            lines.append(t("render_mz", side=t("side_blue" if b < o else "side_orange")))
    if p.get("crowning"):
        lines.append(t("render_champion", name=p["crowning"].get("teamName")))
    if p.get("notes"):
        lines.append(t("render_note", note=p["notes"]))
    return "\n".join(lines)
