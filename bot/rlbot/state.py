"""Pure functions on the match body (the same JSON the API stores in a draft). No network, no Discord."""
import copy

STATS = {"goles": "goals", "asist": "assists", "salv": "saves", "tiros": "shots", "puntos": "points", "autogol": "ownGoals"}
SIDES = {"azul": "BLUE", "naranja": "ORANGE"}
ALIASES = {"pp": "Pepe", "vic": "Vict0r03", "os": "Ozz"}


class StateError(Exception):
    pass


def canon(name):
    return ALIASES.get(name.lower(), name)


def blank(day):
    return {"playedOn": day, "players": []}


def side_of(word):
    s = SIDES.get(word.lower())
    if not s:
        raise StateError("El lado es 'azul' o 'naranja'.")
    return s


def new_player(name, side, bot=False):
    return {"playerName": name, "side": side, "points": 0, "goals": 0, "assists": 0, "saves": 0, "shots": 0,
            "ownGoals": 0, "mvp": False, "bot": bot}


def set_side(p, side, names):
    """Replace the players of a side, keeping the stats of anyone who stays."""
    p = copy.deepcopy(p)
    keep = {x["playerName"].lower(): x for x in p["players"] if x["side"] == side}
    others = [x for x in p["players"] if x["side"] != side]
    mine = []
    for n in names:
        n = canon(n)
        if n.lower() in {x["playerName"].lower() for x in others}:
            raise StateError(f"{n} ya esta del otro lado.")
        mine.append(keep.get(n.lower()) or new_player(n, side))
    for x in keep.values():
        if x["bot"] and x not in mine:
            mine.append(x)
    p["players"] = others + mine
    return p


def find(p, name):
    n = canon(name).lower()
    hit = [x for x in p["players"] if x["playerName"].lower() == n]
    if not hit:
        raise StateError(f"{canon(name)} no esta en el partido. Usa !azul o !naranja primero.")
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
        problems.append("faltan jugadores de un lado")
    t = totals(p)
    if p.get("blueScore") is None and p.get("orangeScore") is None and (t["BLUE"] or t["ORANGE"]):
        p["blueScore"], p["orangeScore"] = t["BLUE"], t["ORANGE"]
    if p.get("blueScore") is None or p.get("orangeScore") is None:
        problems.append("falta el marcador (!marcador 3-2)")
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
    return given or (" / ".join(names) if names else "(vacio)")


def render(p):
    lines = [f"Partido del {p.get('playedOn')}" + (" (FINAL)" if p.get("finalMatch") else "") + (" (extra)" if p.get("wentOvertime") else "")]
    b, o = p.get("blueScore"), p.get("orangeScore")
    lines.append(f"Marcador: {'?' if b is None else b}-{'?' if o is None else o}" + (f" · modo {p['mode']}" if p.get("mode") else ""))
    for side, nombre in (("BLUE", "Azul"), ("ORANGE", "Naranja")):
        lines.append(f"{nombre}: {label(p, side)}")
        for x in p["players"]:
            if x["side"] == side:
                flags = (" MVP" if x["mvp"] else "") + (" bot" if x["bot"] else "")
                lines.append(f"  {x['playerName']}: {x['goals']}g {x['assists']}a {x['saves']}s {x['shots']}t {x['points']}pts"
                             + (f" {x['ownGoals']}ag" if x["ownGoals"] else "") + flags)
    if p.get("blueLed") and p.get("orangeLed"):
        lines.append("Mazapan: el que perdio iba ganando")
    if p.get("crowning"):
        lines.append(f"Campeon: {p['crowning'].get('teamName')}")
    if p.get("notes"):
        lines.append(f"Nota: {p['notes']}")
    return "\n".join(lines)
