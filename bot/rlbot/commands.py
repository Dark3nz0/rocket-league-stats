"""Command handling without Discord: text in, list of replies out. main.py connects it to the channel."""
import json
import os
import shlex
import time
from datetime import date

from . import messages as M
from . import state as S
from .api import ApiError

WRITE = {"nuevo", "azul", "naranja", "equipo", "marcador", "ganador", "modo", "extra", "mz", "nota", "stats", "goles", "asist",
         "salv", "tiros", "puntos", "autogol", "mvp", "bot", "quitar", "final", "campeon", "ok", "cancelar", "deshacer",
         "borrar", "aqui", "seva", "invitado", "fecha"}
READ = {"ver", "quienes", "partidos", "borradores", "resumen", "previa", "finales", "historial", "duelo", "ayuda"}


class Store:
    """Small JSON file: per channel the open draft id, the night's date, who is here and the last saved matches."""
    def __init__(self, path):
        self.path = path
        try:
            self.data = json.load(open(path)) if path else {}
        except (OSError, ValueError):
            self.data = {}

    def ch(self, channel):
        return self.data.setdefault(str(channel), {"draft": None, "day": None, "here": [], "guests": [], "saved": []})

    def save(self):
        if self.path:
            os.makedirs(os.path.dirname(self.path) or ".", exist_ok=True)
            json.dump(self.data, open(self.path, "w"))


class Bot:
    def __init__(self, api, whitelist, store, today=None):
        self.api, self.whitelist, self.store = api, set(str(x) for x in whitelist), store
        self.today = today or (lambda: date.today().isoformat())

    # ---- entry point ----
    def handle(self, channel, user_id, user_name, text):
        text = text.strip()
        if not text.startswith("!"):
            return []
        try:
            parts = shlex.split(text[1:])
        except ValueError:
            parts = text[1:].split()
        if not parts:
            return []
        cmd, args = parts[0].lower(), parts[1:]
        if cmd not in WRITE and cmd not in READ:
            return [M.UNKNOWN_CMD]
        if cmd in WRITE and str(user_id) not in self.whitelist:
            return [M.NOT_ALLOWED]
        actor = f"discord:{user_name}"
        try:
            return getattr(self, "c_" + cmd)(str(channel), actor, args, text)
        except S.StateError as e:
            return [str(e)]
        except ApiError as e:
            return [f"La API dijo {e.status}: {e.detail}"]
        except (ValueError, IndexError):
            return ["No entendi los argumentos. Usa !ayuda."]

    # ---- helpers ----
    def day(self, ch):
        return self.store.ch(ch)["day"] or self.today()

    def draft(self, ch, actor, create=False):
        """The open draft of the channel: (id, body). Created on demand when create=True."""
        c = self.store.ch(ch)
        if c["draft"]:
            try:
                d = self.api.get(f"/matches/drafts/{c['draft']}")
                if d["status"] in ("PENDING", "OCR_READY"):
                    return d["id"], d["payload"] or S.blank(d["matchDate"])
            except ApiError:
                pass
            c["draft"] = None
        if not create:
            raise S.StateError(M.NO_OPEN)
        day = self.day(ch)
        d = self.api.write("POST", "/matches/drafts", actor, json={
            "externalRef": f"discord:{ch}:{int(time.time())}", "source": "DISCORD", "matchDate": day, "payload": S.blank(day)})
        c["draft"] = d["id"]
        self.store.save()
        return d["id"], d["payload"] or S.blank(day)

    def put(self, did, actor, body):
        self.api.write("PATCH", f"/matches/drafts/{did}", actor, json=body)

    def edit(self, ch, actor, fn, create=True):
        did, p = self.draft(ch, actor, create=create)
        p = fn(p)
        self.put(did, actor, p)
        return p

    @staticmethod
    def sides_args(args):
        return S.side_of(args[0]), args[1:]

    def resolve(self, who):
        """A team from words: a team name, else the players that form it. Returns the API answer (may be known=false)."""
        text = " ".join(who)
        try:
            return self.api.get("/teams/resolve", name=text)
        except ApiError as e:
            if e.status != 404:
                raise
        names = [S.canon(w) for w in who]
        return self.api.get("/teams/resolve", players=",".join(names))

    def pair(self, args):
        if "vs" not in [a.lower() for a in args]:
            raise ValueError
        i = [a.lower() for a in args].index("vs")
        return args[:i], args[i + 1:]

    def team_title(self, r):
        return r.get("name") or " / ".join(r.get("players") or []) or "?"

    # ---- write commands ----
    def c_nuevo(self, ch, actor, args, text):
        c = self.store.ch(ch)
        if c["draft"]:
            try:
                self.api.write("POST", f"/matches/drafts/{c['draft']}/discard", actor)
            except ApiError:
                pass
            c["draft"] = None
        self.draft(ch, actor, create=True)
        here = ", ".join(c["here"] + c["guests"]) or "nadie anotado (!aqui)"
        return [M.OPENED.format(day=self.day(ch), present=here)]

    def c_azul(self, ch, actor, args, text):
        return self._side(ch, actor, "BLUE", args)

    def c_naranja(self, ch, actor, args, text):
        return self._side(ch, actor, "ORANGE", args)

    def _side(self, ch, actor, side, names):
        if not names:
            raise ValueError
        p = self.edit(ch, actor, lambda p: S.set_side(p, side, names))
        names = [S.canon(n) for n in names]
        try:
            r = self.api.get("/teams/resolve", players=",".join(names))
        except ApiError as e:
            if e.status != 404:
                raise
            r = {"known": False, "unknownPlayer": True}
        extra = f" Es {r['name']}." if r.get("hasName") else (" Ese equipo no tiene nombre." if r.get("known") else (" Jugador nuevo, se creara al guardar." if r.get("unknownPlayer") else " Nunca han jugado juntos."))
        return [f"{'Azul' if side == 'BLUE' else 'Naranja'}: {', '.join(names)}.{extra}"]

    def c_equipo(self, ch, actor, args, text):
        side, name = self.sides_args(args)
        r = self.api.get("/teams/resolve", name=" ".join(name))
        key = "blueTeamName" if side == "BLUE" else "orangeTeamName"

        def fn(p):
            if r.get("players") and not any(x["side"] == side for x in p["players"]):
                p = S.set_side(p, side, r["players"])
            p = dict(p)
            p[key] = r["name"] or " ".join(name)
            return p
        self.edit(ch, actor, fn)
        return [f"{r['name']}: {', '.join(r.get('players') or [])}"]

    def c_marcador(self, ch, actor, args, text):
        b, o = args[0].replace(":", "-").split("-")
        self.edit(ch, actor, lambda p: {**p, "blueScore": int(b), "orangeScore": int(o)})
        return [f"Marcador {int(b)}-{int(o)}."]

    def c_ganador(self, ch, actor, args, text):
        side = S.side_of(args[0])
        def fn(p):
            t = S.totals(p)
            b, o = p.get("blueScore"), p.get("orangeScore")
            if b is None or o is None:
                b, o = (1, 0) if side == "BLUE" else (0, 1)
            if (b > o) != (side == "BLUE"):
                raise S.StateError("El marcador no coincide con ese ganador; usa !marcador.")
            return {**p, "blueScore": b, "orangeScore": o}
        self.edit(ch, actor, fn)
        return [f"Gana {args[0]}."]

    def c_modo(self, ch, actor, args, text):
        m = args[0].upper()
        if m not in ("2V2", "3V3", "4V4"):
            raise ValueError
        self.edit(ch, actor, lambda p: {**p, "mode": m})
        return [f"Modo {m}."]

    def c_extra(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: {**p, "wentOvertime": True})
        return ["Tiempo extra."]

    def c_mz(self, ch, actor, args, text):
        who = " ".join(args)
        did, p = self.draft(ch, actor)
        if args and args[0].lower() in S.SIDES:
            side = S.side_of(args[0])
        else:
            r = self.resolve(args)
            names = {x.lower() for x in (r.get("players") or [])}
            mine = {s for s in ("BLUE", "ORANGE") if names and names <= {x["playerName"].lower() for x in p["players"] if x["side"] == s}}
            if len(mine) != 1:
                raise S.StateError("No supe de que lado es ese equipo; usa !mz azul o !mz naranja.")
            side = mine.pop()
        b, o = p.get("blueScore"), p.get("orangeScore")
        if b is not None and o is not None and ((b > o) if side == "BLUE" else (o > b)):
            raise S.StateError("Ese lado gano; el mazapan es del que iba ganando y perdio.")
        self.put(did, actor, {**p, "blueLed": True, "orangeLed": True})
        return [f"Mazapan: {'azul' if side == 'BLUE' else 'naranja'} iba ganando y perdio."]

    def c_nota(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: {**p, "notes": " ".join(args)})
        return ["Nota guardada."]

    def c_stats(self, ch, actor, args, text):
        vals = [int(x) for x in args[1:6]]
        if not vals:
            raise ValueError
        self.edit(ch, actor, lambda p: S.set_stats(p, args[0], vals))
        return [f"{S.canon(args[0])}: " + " ".join(f"{n}={v}" for n, v in zip(("goles", "asist", "salv", "tiros", "puntos"), vals))]

    def _one(self, ch, actor, args, key):
        v = int(args[1])
        self.edit(ch, actor, lambda p: S.set_stat(p, args[0], S.STATS[key], v))
        return [f"{S.canon(args[0])}: {key} {v}"]

    def c_goles(self, ch, actor, args, text): return self._one(ch, actor, args, "goles")
    def c_asist(self, ch, actor, args, text): return self._one(ch, actor, args, "asist")
    def c_salv(self, ch, actor, args, text): return self._one(ch, actor, args, "salv")
    def c_tiros(self, ch, actor, args, text): return self._one(ch, actor, args, "tiros")
    def c_puntos(self, ch, actor, args, text): return self._one(ch, actor, args, "puntos")
    def c_autogol(self, ch, actor, args, text): return self._one(ch, actor, args, "autogol")

    def c_mvp(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: S.set_mvp(p, args[0]))
        return [f"MVP: {S.canon(args[0])}."]

    def c_bot(self, ch, actor, args, text):
        side = S.side_of(args[0]); n = int(args[1]) if len(args) > 1 else 1
        self.edit(ch, actor, lambda p: S.add_bots(p, side, n))
        return [f"{n} bot(s) en {args[0]}."]

    def c_quitar(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: S.remove(p, args[0]))
        return [f"{S.canon(args[0])} fuera del partido."]

    def c_final(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: {**p, "finalMatch": True})
        return ["Es la final de la noche. Usa !campeon \"Nombre\" si el campeon cambia de nombre."]

    def c_campeon(self, ch, actor, args, text):
        name = " ".join(args)
        self.edit(ch, actor, lambda p: {**p, "finalMatch": True, "crowning": {"teamName": name}})
        return [f"Campeon: {name}."]

    def c_cancelar(self, ch, actor, args, text):
        c = self.store.ch(ch)
        did, _ = self.draft(ch, actor)
        self.api.write("POST", f"/matches/drafts/{did}/discard", actor)
        c["draft"] = None
        self.store.save()
        return [M.CANCELLED]

    def c_ok(self, ch, actor, args, text):
        did, p = self.draft(ch, actor)
        body, problems = S.finalize(p)
        if problems:
            return ["Falta: " + ", ".join(problems) + "."]
        self.put(did, actor, body)
        d = self.api.write("POST", f"/matches/drafts/{did}/confirm", actor, json={})
        c = self.store.ch(ch)
        c["draft"] = None
        c["saved"] = (c["saved"] + [{"id": d["resultingMatchId"], "by": actor}])[-20:]
        self.store.save()
        m = self.api.get(f"/matches/{d['resultingMatchId']}")
        out = [M.SAVED.format(id=m["id"], blue=m["blueTeam"] or S.label(body, "BLUE"), bs=m["blueScore"], os=m["orangeScore"],
                              orange=m["orangeTeam"] or S.label(body, "ORANGE"), extra=" (extra)" if m.get("wentOvertime") else "")]
        if m.get("mazapanSide"):
            out[0] += f" · mazapan de {'azul' if m['mazapanSide'] == 'BLUE' else 'naranja'}"
        if m.get("roscaSide"):
            out[0] += f" · rosca de {'azul' if m['roscaSide'] == 'BLUE' else 'naranja'}"
        cr = m.get("crowning")
        if cr:
            todo = [n for n, k in (("nombre", "needsName"), ("logo", "needsLogo"), ("escena", "needsScene")) if cr.get(k)]
            out.append(f"Campeon: {cr.get('teamLabel')}" + (f" (falta {', '.join(todo)})" if todo else ""))
        return out

    def c_deshacer(self, ch, actor, args, text):
        c = self.store.ch(ch)
        mine = [s for s in c["saved"] if s["by"] == actor]
        if not mine:
            return [M.NOTHING_TO_UNDO]
        mid = mine[-1]["id"]
        self.api.write("DELETE", f"/matches/{mid}", actor)
        c["saved"].remove(mine[-1])
        self.store.save()
        return [M.UNDONE.format(id=mid)]

    def c_borrar(self, ch, actor, args, text):
        mid = int(args[0])
        self.api.write("DELETE", f"/matches/{mid}", actor)
        return [M.UNDONE.format(id=mid)]

    def c_aqui(self, ch, actor, args, text):
        c = self.store.ch(ch)
        for n in map(S.canon, args):
            if n not in c["here"]:
                c["here"].append(n)
        self.store.save()
        return ["Aqui: " + ", ".join(c["here"] + c["guests"])]

    def c_seva(self, ch, actor, args, text):
        c = self.store.ch(ch)
        gone = {S.canon(a) for a in args}
        c["here"] = [x for x in c["here"] if x not in gone]
        c["guests"] = [x for x in c["guests"] if x not in gone]
        self.store.save()
        return ["Aqui: " + (", ".join(c["here"] + c["guests"]) or "nadie")]

    def c_invitado(self, ch, actor, args, text):
        c = self.store.ch(ch)
        for n in map(S.canon, args):
            if n not in c["guests"]:
                c["guests"].append(n)
        self.store.save()
        return ["Aqui: " + ", ".join(c["here"] + c["guests"])]

    def c_fecha(self, ch, actor, args, text):
        date.fromisoformat(args[0])
        self.store.ch(ch)["day"] = args[0]
        self.store.save()
        return [f"La noche es {args[0]}."]

    # ---- read commands ----
    def c_ayuda(self, ch, actor, args, text):
        return [M.HELP]

    def c_ver(self, ch, actor, args, text):
        did, p = self.draft(ch, actor)
        body, problems = S.finalize(p)
        return [S.render(body) + ("\nFalta: " + ", ".join(problems) if problems else "")]

    def c_quienes(self, ch, actor, args, text):
        c = self.store.ch(ch)
        return ["Aqui: " + (", ".join(c["here"] + c["guests"]) or "nadie anotado")]

    def c_partidos(self, ch, actor, args, text):
        day = self.day(ch)
        page = self.api.get("/matches", **{"from": day, "to": day, "size": 15})
        rows = page.get("content", [])
        return ["\n".join(f"{m['id']}: {m['blueTeam']} {m['blueScore']}-{m['orangeScore']} {m['orangeTeam']}" for m in rows) or f"Sin partidos el {day}."]

    def c_borradores(self, ch, actor, args, text):
        ds = [d for d in self.api.get("/matches/drafts") if d["status"] in ("PENDING", "OCR_READY")]
        return ["\n".join(f"{d['id']}: {d['status']} {d['matchDate']} ({d['source']})" for d in ds) or "No hay borradores abiertos."]

    def c_resumen(self, ch, actor, args, text):
        s = self.api.get(f"/sessions/{self.day(ch)}")
        sm = s["summary"]
        out = f"Noche {sm['date']}: {sm['matches']} partidos, {sm['roscas']} roscas, {sm['finals']} final(es)."
        if s.get("champion"):
            out += f"\nCampeon: {s['champion']['name']} ({s['champion']['titles']} titulos)"
        if s.get("best"):
            out += f"\nMejor: {s['best']['name']} {s['best']['wins']}G-{s['best']['losses']}P, {s['best']['mvps']} MVP"
        if s.get("worst"):
            out += f"\nPeor: {s['worst']['name']} {s['worst']['wins']}G-{s['worst']['losses']}P"
        return [out]

    def _sides_for_previa(self, ch, actor, args):
        if args:
            a, b = self.pair(args)
            return self.resolve(a), self.resolve(b)
        did, p = self.draft(ch, actor)
        rs = []
        for side in ("BLUE", "ORANGE"):
            names = [x["playerName"] for x in p["players"] if x["side"] == side and not x["bot"]]
            if not names:
                raise S.StateError("Faltan jugadores en el partido abierto (!azul, !naranja).")
            rs.append(self.api.get("/teams/resolve", players=",".join(names)))
        return rs

    def _matchup(self, a, b, **bounds):
        if not a.get("teamId") or not b.get("teamId"):
            return "Uno de los equipos nunca ha jugado junto, no hay historial."
        return fmt_matchup(self.api.get("/stats/matchup", team1=a["teamId"], team2=b["teamId"], **bounds), self.team_title(a), self.team_title(b))

    def c_previa(self, ch, actor, args, text):
        a, b = self._sides_for_previa(ch, actor, args)
        return [self._matchup(a, b, date=self.day(ch))]

    def c_historial(self, ch, actor, args, text):
        a, b = self.pair(args)
        return [self._matchup(self.resolve(a), self.resolve(b))]

    def c_finales(self, ch, actor, args, text):
        if "vs" in [x.lower() for x in args]:
            a, b = self.pair(args)
            return [self._matchup(self.resolve(a), self.resolve(b), finalsOnly="true")]
        r = self.resolve(args)
        if not r.get("teamId"):
            return ["Ese equipo nunca ha jugado junto."]
        return [fmt_profile(self.api.get(f"/stats/teams/{r['teamId']}/profile", finalsOnly="true"), self.team_title(r))]

    def c_duelo(self, ch, actor, args, text):
        a, b = self.pair(args)
        ids = {p["name"].lower(): p["id"] for p in self.api.get("/players", size=200)}
        i, j = ids.get(S.canon(" ".join(a)).lower()), ids.get(S.canon(" ".join(b)).lower())
        if not i or not j:
            raise S.StateError("No encontre a uno de los jugadores.")
        h = self.api.get("/stats/head-to-head/players", player1=i, player2=j, date=None)
        return [f"{S.canon(' '.join(a))} vs {S.canon(' '.join(b))}: {h['matches']} partidos, {h['firstWins']}-{h['secondWins']} ({h['draws']} empates), "
                f"goles {h['firstGoals']}-{h['secondGoals']}, roscas {h['firstRoscas']}-{h['secondRoscas']}, marcador mas comun {h['mostFrequentScore']['score'] if h.get('mostFrequentScore') else '-'}"]

    # ---- photo ----
    def photo(self, channel, user_id, user_name, message_id, filename, content_type, data):
        if str(user_id) not in self.whitelist:
            return [M.NOT_ALLOWED]
        ch, actor = str(channel), f"discord:{user_name}"
        files = {"file": (filename, data, content_type or "image/png")}
        try:
            c = self.store.ch(ch)
            if c["draft"]:
                try:
                    self.draft(ch, actor)
                    self.api.write("POST", f"/matches/drafts/{c['draft']}/image", actor, files=files)
                    return ["Foto agregada al partido abierto. Usa !ver para revisar."]
                except S.StateError:
                    pass
            r = self.api.write("POST", "/matches/screenshot", actor, files=files,
                               params={"externalRef": f"discord:msg:{message_id}", "source": "DISCORD", "playedOn": self.day(ch)})
            c["draft"] = r["draftId"]
            self.store.save()
            note = "Lei algo de la foto." if r.get("draft") else "Foto guardada; no hay lector configurado, captura los datos a mano."
            return [f"Partido abierto con la foto. {note} Usa !ver."]
        except ApiError as e:
            return [f"La API dijo {e.status}: {e.detail}"]


def pct(x):
    return "-" if x is None else f"{round(x * 100)}%"


def fmt_matchup(m, a, b):
    t1, t2 = m["team1"], m["team2"]
    if not m["meetings"]:
        return f"{a} vs {b}: sin partidos en ese rango."
    lines = [f"**{a} vs {b}** ({m['meetings']} partidos)",
             f"Record: {m['team1Wins']}-{m['team2Wins']}" + (f" ({m['draws']} empates)" if m["draws"] else "") +
             f" · goles {t1['goalsFor']}-{t2['goalsFor']}" + (f" · marcador mas comun {m['mostFrequentScore']['score']}" if m.get("mostFrequentScore") else "") +
             (f" · ultimo {m['lastMeeting']}" if m.get("lastMeeting") else ""),
             f"Probabilidad de ganar: {a} {pct(m['winChance']['team1'])} / {b} {pct(m['winChance']['team2'])} (base {m['winChance']['basedOnMatches']} partidos)",
             f"Rosca {pct(m['rosca']['rate'])} · super rosca {pct(m['superRosca']['rate'])} · mazapan {pct(m['mazapan']['rate'])}",
             f"{a}: azul {t1['colors']['blue']} (gana {t1['colors']['blueWins']}), naranja {t1['colors']['orange']} (gana {t1['colors']['orangeWins']})",
             f"{b}: azul {t2['colors']['blue']} (gana {t2['colors']['blueWins']}), naranja {t2['colors']['orange']} (gana {t2['colors']['orangeWins']})"]
    for n, t in ((a, t1), (b, t2)):
        if t.get("currentStreak"):
            lines.append(f"{n}: racha {t['currentStreak']['type']} x{t['currentStreak']['length']} · ultimos {' '.join(r[0] for r in t['lastResults'])}")
    return "\n".join(lines)


def fmt_profile(t, name):
    if not t["matches"]:
        return f"{name}: sin finales."
    c = t["colors"]
    return (f"**{name}, solo finales**: {t['matches']} jugadas, {t['wins']} ganadas, {t['losses']} perdidas, {t['draws']} empates\n"
            f"Goles {t['goalsFor']}-{t['goalsAgainst']} · roscas dadas {t['roscasGiven']} / sufridas {t['roscasSuffered']} · super rosca {t['superRoscas']} · "
            f"mazapan {t['mazapans']} · remontadas {t['comebackWins']}\nAzul {c['blue']} (gana {c['blueWins']}), naranja {c['orange']} (gana {c['orangeWins']})\n"
            f"Primera {t['firstMatch']} · ultima {t['lastMatch']} · ultimos {' '.join(r[0] for r in t['lastResults'])}")
