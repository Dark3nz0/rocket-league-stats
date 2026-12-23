"""Command handling without Discord: text in, list of replies out. main.py connects it to the channel."""
import copy
import json
import logging
import os
import shlex
import threading
import time
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from . import i18n
from . import state as S
from .api import ApiError
from .i18n import t

log = logging.getLogger("rlbot")
MAX_REPLY = 1900
MAX_PHOTO = 10 * 1024 * 1024

WRITE = {"nuevo", "azul", "naranja", "equipo", "equipos", "marcador", "ganador", "modo", "extra", "mz", "nota", "stats", "goles", "asist",
         "salv", "tiros", "puntos", "autogol", "mvp", "bot", "quitar", "final", "campeon", "ok", "cancelar", "deshacer",
         "borrar", "aqui", "seva", "invitado", "fecha", "foto", "probar"}
READ = {"ver", "quienes", "partidos", "borradores", "resumen", "previa", "finales", "historial", "duelo", "ayuda", "fotos"}


def chunk(text, limit=MAX_REPLY):
    """Split a reply into messages under Discord's limit, on line breaks when possible. Nothing is dropped."""
    out = []
    while len(text) > limit:
        cut = text.rfind("\n", 0, limit + 1)
        if cut <= 0:
            out.append(text[:limit]); text = text[limit:]
        else:
            out.append(text[:cut]); text = text[cut + 1:]
    return out + [text]


def nat(x, top=None):
    """A non-negative whole number from text (ValueError otherwise)."""
    v = int(x)
    if v < 0 or (top is not None and v > top):
        raise ValueError(x)
    return v


def session_day(now=None):
    """The night a match belongs to (BR-SESSION-1): Mexico City local time minus 6 hours, so games after midnight count for Thursday.
    The container clock is UTC, so date.today() would already say Friday while the group is still playing."""
    now = now or datetime.now(ZoneInfo("America/Mexico_City"))
    return (now - timedelta(hours=6)).date().isoformat()


class Store:
    """Small JSON file: per channel the open draft id, the night's date, who is here and the last saved matches."""
    def __init__(self, path):
        self.path = path
        try:
            with open(path) as f:
                self.data = json.load(f)
        except (OSError, ValueError, TypeError):
            self.data = {}
        if not isinstance(self.data, dict):
            self.data = {}

    def ch(self, channel):
        c = self.data.get(str(channel))
        if not isinstance(c, dict):
            c = self.data[str(channel)] = {}
        for k, v in (("draft", None), ("day", None), ("here", []), ("guests", []), ("saved", []), ("next_kind", None)):
            if k not in c or (isinstance(v, list) and not isinstance(c[k], list)):
                c[k] = list(v) if isinstance(v, list) else v
        return c

    def save(self):
        if self.path:
            os.makedirs(os.path.dirname(self.path) or ".", exist_ok=True)
            tmp = self.path + ".tmp"
            with open(tmp, "w") as f:
                json.dump(self.data, f)
            os.replace(tmp, self.path)


class Bot:
    def __init__(self, api, whitelist, store, today=None):
        self.api, self.whitelist, self.store = api, set(str(x) for x in whitelist), store
        self.today = today or session_day
        self.lock = threading.RLock()   # messages run in threads; draft edits are read-modify-write

    # ---- entry point ----
    def handle(self, channel, user_id, user_name, text):
        with self.lock:
            try:
                out = self._handle(channel, user_id, user_name, text)
            except Exception:
                log.exception("command failed: %r", text[:200])
                out = [t("internal_error")]
        return [m for r in out for m in chunk(r)]

    def _handle(self, channel, user_id, user_name, text):
        text = text.strip()
        if not text.startswith("!"):
            return []
        try:
            parts = shlex.split(text[1:])
        except ValueError:
            parts = text[1:].split()
        if not parts:
            return []
        cmd, args = i18n.command(parts[0].lower()), parts[1:]
        if cmd not in WRITE and cmd not in READ:
            return [t("unknown_cmd")]
        if cmd in WRITE and str(user_id) not in self.whitelist:
            return [t("not_allowed")]
        actor = f"discord:{user_name}"
        try:
            return getattr(self, "c_" + cmd)(str(channel), actor, args, text)
        except S.StateError as e:
            return [str(e)]
        except ApiError as e:
            return [t("api_said", status=e.status, detail=e.detail)]
        except (ValueError, IndexError):
            return [t("bad_args")]

    # ---- helpers ----
    def day(self, ch):
        return self.store.ch(ch)["day"] or self.today()

    def draft(self, ch, actor, create=False, any_day=False):
        """The open draft of the night: (id, body). The server knows which one is open (one game at a time), the bot keeps no id.
        An open draft of ANOTHER day is never silently mixed with tonight's: the bot says so (any_day=True is for !cancelar and !nuevo)."""
        day = self.day(ch)
        try:
            d = self.api.get("/matches/drafts/open", date=None if any_day else day)
        except ApiError as e:
            if e.status != 404:
                raise
            try:
                other = self.api.get("/matches/drafts/open")
            except ApiError as e2:
                if e2.status != 404:
                    raise
                other = None
            if other:
                raise S.StateError(t("open_other_day", day=other["matchDate"]))
            if not create:
                raise S.StateError(t("no_open"))
            d = self.api.write("POST", "/matches/drafts/open", actor, json={"matchDate": day, "source": "DISCORD"})
        return d["id"], S.normalize(d["payload"] or S.blank(d["matchDate"] or day))

    def put(self, did, actor, body, old=None):
        """Send the body to the draft. With old, only what changed goes: the rest came from screenshots or earlier commands and is not retyped."""
        if old is not None:
            body = {**{k: v for k, v in body.items() if old.get(k) != v}, **{k: None for k in old if k not in body}}
            if not body:
                return
        self.api.write("PATCH", f"/matches/drafts/{did}", actor, json=body)

    def edit(self, ch, actor, fn, create=True):
        did, p = self.draft(ch, actor, create=create)
        old = p
        p = fn(copy.deepcopy(old))
        self.put(did, actor, p, old)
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
        if not args[:i] or not args[i + 1:]:
            raise ValueError
        return args[:i], args[i + 1:]

    def team_title(self, r):
        return r.get("name") or " / ".join(r.get("players") or []) or "?"

    # ---- write commands ----
    def c_nuevo(self, ch, actor, args, text):
        c = self.store.ch(ch)
        try:
            did, _ = self.draft(ch, actor, any_day=True)
            self.api.write("POST", f"/matches/drafts/{did}/discard", actor)
        except (S.StateError, ApiError):
            pass
        self.draft(ch, actor, create=True)
        here = ", ".join(c["here"] + c["guests"]) or t("nobody_listed")
        return [t("opened", day=self.day(ch), present=here)]

    def c_azul(self, ch, actor, args, text):
        return self._side(ch, actor, "BLUE", args)

    def c_naranja(self, ch, actor, args, text):
        return self._side(ch, actor, "ORANGE", args)

    def _side(self, ch, actor, side, names):
        if not names:
            raise ValueError
        signed = [n for n in names if n[:1] in "+-" and len(n) > 1]
        if signed:
            if len(signed) != len(names):
                raise ValueError    # either every name has + or -, or none does
            adds, removes = [n[1:] for n in names if n[0] == "+"], [n[1:] for n in names if n[0] == "-"]
            p = self.edit(ch, actor, lambda p: S.edit_side(p, side, adds, removes))
            names = [x["playerName"] for x in p["players"] if x["side"] == side and not x["bot"]]
            if not names:
                return [t("side_emptied", side=t("Side_blue" if side == "BLUE" else "Side_orange"))]
        else:
            p = self.edit(ch, actor, lambda p: S.set_side(p, side, names))
            names = [S.canon(n) for n in names]
        try:
            r = self.api.get("/teams/resolve", players=",".join(names))
        except ApiError as e:
            if e.status != 404:
                raise
            r = {"known": False, "unknownPlayer": True}
        extra = t("team_named", name=r["name"]) if r.get("hasName") else (t("team_unnamed") if r.get("known") else (t("team_new_player") if r.get("unknownPlayer") else t("team_never")))
        return [t("side_set", side=t("Side_blue" if side == "BLUE" else "Side_orange"), names=", ".join(names), extra=extra)]

    def c_equipo(self, ch, actor, args, text):
        side, name = self.sides_args(args)
        if not name:
            raise ValueError
        r = self.api.get("/teams/resolve", name=" ".join(name))
        key = "blueTeamName" if side == "BLUE" else "orangeTeamName"

        def fn(p):
            if r.get("players") and not any(x["side"] == side for x in p["players"]):
                p = S.set_side(p, side, r["players"])
            p = dict(p)
            p[key] = r["name"] or " ".join(name)
            return p
        self.edit(ch, actor, fn)
        return [t("team_line", name=r["name"], players=", ".join(r.get("players") or []))]

    def _team_part(self, words):
        """(team name or None, players, resolve answer) for 'a team name' or 'some players'."""
        text = " ".join(words)
        try:
            r = self.api.get("/teams/resolve", name=text)
            if r.get("players"):
                return r.get("name") or text, r["players"], r
        except ApiError as e:
            if e.status != 404:
                raise
        names = [S.canon(w) for w in words]
        try:
            r = self.api.get("/teams/resolve", players=",".join(names))
        except ApiError as e:
            if e.status != 404:
                raise
            r = {"known": False, "unknownPlayer": True}
        return (r.get("name") if r.get("hasName") else None), names, r

    def c_equipos(self, ch, actor, args, text):
        left, right = self.pair(args)
        parts = []
        for words in (left, right):
            side = S.side_of(words[0])
            name, players, r = self._team_part(words[1:])
            if not players:
                raise ValueError
            parts.append((side, name, players, r))
        if parts[0][0] == parts[1][0]:
            raise ValueError

        def fn(p):
            for side, name, players, r in parts:
                p = S.set_side(p, side, players)
                p = dict(p)
                key = "blueTeamName" if side == "BLUE" else "orangeTeamName"
                if name:
                    p[key] = name
                else:
                    p.pop(key, None)
            return p
        self.edit(ch, actor, fn)
        out = []
        for side, name, players, r in parts:
            extra = t("team_named", name=name) if name else (t("team_unnamed") if r.get("known") else (t("team_new_player") if r.get("unknownPlayer") else t("team_never")))
            out.append(t("teams_line", side=t("Side_blue" if side == "BLUE" else "Side_orange"), label=name or ", ".join(players), extra="" if name else extra))
        return ["\n".join(out)]

    def c_marcador(self, ch, actor, args, text):
        b, o = (nat(x) for x in args[0].replace(":", "-").split("-"))
        self.edit(ch, actor, lambda p: {**p, "blueScore": b, "orangeScore": o})
        return [t("score_set", b=b, o=o)]

    def c_ganador(self, ch, actor, args, text):
        side = S.side_of(args[0])
        def fn(p):
            b, o = p.get("blueScore"), p.get("orangeScore")
            if b is None or o is None:
                b, o = (1, 0) if side == "BLUE" else (0, 1)
            if b == o or (b > o) != (side == "BLUE"):
                raise S.StateError(t("winner_mismatch"))
            return {**p, "blueScore": b, "orangeScore": o}
        self.edit(ch, actor, fn)
        return [t("winner_set", side=args[0])]

    def c_modo(self, ch, actor, args, text):
        m = args[0].upper()
        if m not in ("2V2", "3V3", "4V4"):
            raise ValueError
        self.edit(ch, actor, lambda p: {**p, "mode": m})
        return [t("mode_set", mode=m)]

    def c_extra(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: {**p, "wentOvertime": True})
        return [t("overtime_set")]

    def c_mz(self, ch, actor, args, text):
        if args:
            raise ValueError
        did, p = self.draft(ch, actor)
        b, o = p.get("blueScore"), p.get("orangeScore")
        if b is None and o is None:
            tot = S.totals(p)
            b, o = (tot["BLUE"], tot["ORANGE"]) if tot["BLUE"] or tot["ORANGE"] else (None, None)
        if b is None or o is None or b == o:
            raise S.StateError(t("mz_need_score"))
        self.put(did, actor, {**p, "blueLed": True, "orangeLed": True}, p)
        return [t("mz_set", side=t("side_blue" if b < o else "side_orange"))]

    def c_nota(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: {**p, "notes": " ".join(args)})
        return [t("note_saved")]

    def c_stats(self, ch, actor, args, text):
        vals = [nat(x) for x in args[1:]]
        if not vals or len(vals) > 5:
            raise ValueError
        self.edit(ch, actor, lambda p: S.set_stats(p, args[0], vals))
        return [t("stat_line", name=S.canon(args[0]), stats=" ".join(f"{n}={v}" for n, v in zip(t("stat_names").split(), vals)))]

    def _one(self, ch, actor, args, key):
        v = nat(args[1])
        self.edit(ch, actor, lambda p: S.set_stat(p, args[0], S.STATS[key], v))
        return [t("stat_one", name=S.canon(args[0]), key=key, v=v)]

    def c_goles(self, ch, actor, args, text): return self._one(ch, actor, args, "goles")
    def c_asist(self, ch, actor, args, text): return self._one(ch, actor, args, "asist")
    def c_salv(self, ch, actor, args, text): return self._one(ch, actor, args, "salv")
    def c_tiros(self, ch, actor, args, text): return self._one(ch, actor, args, "tiros")
    def c_puntos(self, ch, actor, args, text): return self._one(ch, actor, args, "puntos")
    def c_autogol(self, ch, actor, args, text): return self._one(ch, actor, args, "autogol")

    def c_mvp(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: S.set_mvp(p, args[0]))
        return [t("mvp_set", name=S.canon(args[0]))]

    def c_bot(self, ch, actor, args, text):
        side = S.side_of(args[0]); n = nat(args[1], 4) if len(args) > 1 else 1
        if n < 1:
            raise ValueError
        self.edit(ch, actor, lambda p: S.add_bots(p, side, n))
        return [t("bots_added", n=n, side=args[0])]

    def c_quitar(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: S.remove(p, args[0]))
        return [t("removed", name=S.canon(args[0]))]

    def c_final(self, ch, actor, args, text):
        self.edit(ch, actor, lambda p: {**p, "finalMatch": True})
        return [t("final_set")]

    def c_campeon(self, ch, actor, args, text):
        name = " ".join(args)
        self.edit(ch, actor, lambda p: {**p, "finalMatch": True, "crowning": {"teamName": name}})
        return [t("champion_set", name=name)]

    def c_cancelar(self, ch, actor, args, text):
        c = self.store.ch(ch)
        did, _ = self.draft(ch, actor, any_day=True)
        self.api.write("POST", f"/matches/drafts/{did}/discard", actor)
        return [t("cancelled")]

    def c_probar(self, ch, actor, args, text):
        return self._dry(ch, actor)
    def _dry(self, ch, actor):
        did, p = self.draft(ch, actor)
        body, problems = S.finalize(p)
        if problems:
            return [t("missing", what=", ".join(problems))]
        self.put(did, actor, body, p)
        r = self.api.write("POST", f"/matches/drafts/{did}/dry-run", actor, json={})
        out = t("dry_mode" if self._dry_mode() else "dry_ok", blue=r.get("blueTeamName") or S.label(body, "BLUE"), bs=r["blueScore"], os=r["orangeScore"],
                orange=r.get("orangeTeamName") or S.label(body, "ORANGE"), players=", ".join(r.get("players") or []))
        if r.get("crowned"):
            out += t("dry_crown", label=r.get("champion"))
        return [out]
    @staticmethod
    def _dry_mode():
        return os.environ.get("BOT_DRY_RUN", "").lower() in ("1", "true", "yes")
    def c_ok(self, ch, actor, args, text):
        if self._dry_mode():
            return self._dry(ch, actor)
        did, p = self.draft(ch, actor)
        body, problems = S.finalize(p)
        if problems:
            return [t("missing", what=", ".join(problems))]
        self.put(did, actor, body, p)
        info = self.api.get(f"/matches/drafts/{did}")
        d = self.api.write("POST", f"/matches/drafts/{did}/confirm", actor, json={})
        c = self.store.ch(ch)
        c["saved"] = (c["saved"] + [{"id": d["resultingMatchId"], "by": actor}])[-20:]
        self.store.save()
        m = self.api.get(f"/matches/{d['resultingMatchId']}")
        out = [t("saved", id=m["id"], blue=m["blueTeam"] or S.label(body, "BLUE"), bs=m["blueScore"], os=m["orangeScore"],
                 orange=m["orangeTeam"] or S.label(body, "ORANGE"), extra=t("extra_tag") if m.get("wentOvertime") else "")]
        srcs = [t("src_" + s) for s in (info.get("sources") or []) if s in ("typed", "scoreboard", "roster")]
        if srcs:
            n = len(info.get("conflicts") or [])
            out[0] += "\n" + t("sources_line", src=", ".join(srcs), conf=t("src_conflicts", n=n) if n else "")
        if m.get("mazapanSide"):
            out[0] += t("mz_of", side=t("side_blue" if m["mazapanSide"] == "BLUE" else "side_orange"))
        if m.get("roscaSide"):
            out[0] += t("rosca_of", side=t("side_blue" if m["roscaSide"] == "BLUE" else "side_orange"))
        cr = m.get("crowning")
        if cr:
            todo = [t(n) for n, k in (("todo_name", "needsName"), ("todo_logo", "needsLogo"), ("todo_scene", "needsScene")) if cr.get(k)]
            out.append(t("champion_line", label=cr.get("teamLabel"), todo=t("champion_todo", what=", ".join(todo)) if todo else ""))
        return out

    def c_deshacer(self, ch, actor, args, text):
        c = self.store.ch(ch)
        mine = [s for s in c["saved"] if s["by"] == actor]
        if not mine:
            return [t("nothing_to_undo")]
        mid = mine[-1]["id"]
        try:
            self.api.write("DELETE", f"/matches/{mid}", actor)
        except ApiError as e:
            if e.status != 404:   # 404 = already deleted some other way: just forget it
                raise
        c["saved"].remove(mine[-1])
        self.store.save()
        return [t("undone", id=mid)]

    def c_borrar(self, ch, actor, args, text):
        mid = nat(args[0])
        self.api.write("DELETE", f"/matches/{mid}", actor)
        c = self.store.ch(ch)
        c["saved"] = [s for s in c["saved"] if s["id"] != mid]
        self.store.save()
        return [t("undone", id=mid)]

    @staticmethod
    def _listed(c, name):
        """Already in tonight's list (here or guest), ignoring case: 'hugo' and 'Hugo' are one person."""
        return name.lower() in {x.lower() for x in c["here"] + c["guests"]}

    KINDS = {"inicio": "ROSTER", "start": "ROSTER", "final": "SCOREBOARD"}

    def c_foto(self, ch, actor, args, text):
        """!foto = the next picture is the final screenshot; !foto inicio = the start one; !foto quitar = drop the last picture."""
        word = args[0].lower() if args else "final"
        if word in ("quitar", "remove"):
            did, _ = self.draft(ch, actor)
            ev = self.api.get(f"/matches/drafts/{did}").get("evidence") or []
            if not ev:
                return [t("photo_none")]
            last = ev[-1]
            d = self.api.write("DELETE", f"/matches/drafts/{did}/evidence/{last['id']}", actor)
            return [t("photo_removed", kind=t("kind_roster" if last.get("kind") == "ROSTER" else "kind_final"), n=len(d.get("evidence") or []))]
        if word not in self.KINDS or len(args) > 1:
            raise ValueError
        self.store.ch(ch)["next_kind"] = self.KINDS[word]
        self.store.save()
        return [t("photo_next", kind=t("kind_roster" if self.KINDS[word] == "ROSTER" else "kind_final"))]

    def c_fotos(self, ch, actor, args, text):
        did, _ = self.draft(ch, actor)
        ev = self.api.get(f"/matches/drafts/{did}").get("evidence") or []
        if not ev:
            return [t("photo_none")]
        return [t("photos_list", list="\n".join(t("photo_line", n=n, kind=t("kind_roster" if e.get("kind") == "ROSTER" else "kind_final"),
                                                    read=t("photo_read_yes" if e.get("reader") else "photo_read_no")) for n, e in enumerate(ev, 1)))]

    def c_aqui(self, ch, actor, args, text):
        c = self.store.ch(ch)
        for n in map(S.canon, args):
            if not self._listed(c, n):
                c["here"].append(n)
        self.store.save()
        return [t("here", list=", ".join(c["here"] + c["guests"]))]

    def c_seva(self, ch, actor, args, text):
        c = self.store.ch(ch)
        gone = {S.canon(a).lower() for a in args}
        c["here"] = [x for x in c["here"] if x.lower() not in gone]
        c["guests"] = [x for x in c["guests"] if x.lower() not in gone]
        self.store.save()
        return [t("here", list=", ".join(c["here"] + c["guests"]) or t("nobody"))]

    def c_invitado(self, ch, actor, args, text):
        c = self.store.ch(ch)
        for n in map(S.canon, args):
            if not self._listed(c, n):
                c["guests"].append(n)
        self.store.save()
        return [t("here", list=", ".join(c["here"] + c["guests"]))]

    def c_fecha(self, ch, actor, args, text):
        day = date.fromisoformat(args[0]).isoformat()
        try:                                    # an open match moves to the new day with the night, it is not left behind
            did, _ = self.draft(ch, actor, any_day=True)
            self.api.write("PATCH", f"/matches/drafts/{did}", actor, json={"playedOn": day})
        except (S.StateError, ApiError):
            pass
        self.store.ch(ch)["day"] = day
        self.store.save()
        return [t("night_is", day=day)]

    # ---- read commands ----
    def c_ayuda(self, ch, actor, args, text):
        return i18n.help_messages()

    def c_ver(self, ch, actor, args, text):
        did, p = self.draft(ch, actor)
        body, problems = S.finalize(p)
        out = S.render(body) + (t("missing_inline", what=", ".join(problems)) if problems else "")
        try:
            conflicts = self.api.get(f"/matches/drafts/{did}").get("conflicts") or []
        except ApiError:
            conflicts = []
        if conflicts:
            out += "\n" + t("photo_conflicts", list="\n".join("- " + x for x in conflicts))
        return [out]

    def c_quienes(self, ch, actor, args, text):
        c = self.store.ch(ch)
        return [t("here", list=", ".join(c["here"] + c["guests"]) or t("nobody_noted"))]

    def c_partidos(self, ch, actor, args, text):
        day = self.day(ch)
        page = self.api.get("/matches", **{"from": day, "to": day, "size": 15})
        rows = page.get("content", [])
        return ["\n".join(f"{m['id']}: {m['blueTeam']} {m['blueScore']}-{m['orangeScore']} {m['orangeTeam']}" for m in rows) or t("no_matches_day", day=day)]

    def c_borradores(self, ch, actor, args, text):
        ds = [d for d in self.api.get("/matches/drafts") if d["status"] in ("PENDING", "OCR_READY")]
        return ["\n".join(f"{d['id']}: {d['status']} {d['matchDate']} ({d['source']})" for d in ds) or t("no_drafts")]

    def c_resumen(self, ch, actor, args, text):
        s = self.api.get(f"/sessions/{self.day(ch)}")
        sm = s["summary"]
        out = t("summary", date=sm["date"], matches=sm["matches"], roscas=sm["roscas"], finals=sm["finals"])
        if s.get("champion"):
            out += t("summary_champion", name=s["champion"]["name"], titles=s["champion"]["titles"])
        if s.get("best"):
            out += t("summary_best", name=s["best"]["name"], w=s["best"]["wins"], l=s["best"]["losses"], mvps=s["best"]["mvps"])
        if s.get("worst"):
            out += t("summary_worst", name=s["worst"]["name"], w=s["worst"]["wins"], l=s["worst"]["losses"])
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
                raise S.StateError(t("need_players"))
            rs.append(self.api.get("/teams/resolve", players=",".join(names)))
        return rs

    def _matchup(self, a, b, **bounds):
        if not a.get("teamId") or not b.get("teamId"):
            return t("never_together")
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
        if not args:
            raise ValueError
        r = self.resolve(args)
        if not r.get("teamId"):
            return [t("team_never_together")]
        return [fmt_profile(self.api.get(f"/stats/teams/{r['teamId']}/profile", finalsOnly="true"), self.team_title(r))]

    def c_duelo(self, ch, actor, args, text):
        a, b = self.pair(args)
        ids = {p["name"].lower(): p["id"] for p in self.api.get("/players", size=200)}
        i, j = ids.get(S.canon(" ".join(a)).lower()), ids.get(S.canon(" ".join(b)).lower())
        if not i or not j:
            raise S.StateError(t("player_not_found"))
        h = self.api.get("/stats/head-to-head/players", player1=i, player2=j, date=None)
        ms = h.get("mostFrequentScore")
        return [t("duel", a=S.canon(" ".join(a)), b=S.canon(" ".join(b)), matches=h["matches"], w1=h["firstWins"], w2=h["secondWins"],
                  draws=h["draws"], g1=h["firstGoals"], g2=h["secondGoals"], r1=h["firstRoscas"], r2=h["secondRoscas"], score=ms["score"] if ms else "-")]

    # ---- photo ----
    def photo(self, channel, user_id, user_name, message_id, filename, content_type, data, caption=""):
        if str(user_id) not in self.whitelist:
            return [t("not_allowed")]
        if len(data) > MAX_PHOTO:
            return [t("photo_too_big")]
        with self.lock:
            try:
                return [m for r in self._photo(channel, user_name, message_id, filename, content_type, data, caption) for m in chunk(r)]
            except Exception:
                log.exception("photo failed")
                return [t("internal_error")]

    def is_photo_caption(self, text):
        """True for a message like "!foto inicio" sent together with the picture: the picture takes it, it is not run as a command."""
        try:
            parts = shlex.split((text or "").strip())
        except ValueError:
            return False
        return bool(parts) and parts[0].startswith("!") and i18n.command(parts[0][1:].lower()) == "foto"

    def _photo_kind(self, ch, caption):
        """ROSTER / SCOREBOARD when the caption or an earlier !foto says so, otherwise AUTO (the server decides from the numbers)."""
        if self.is_photo_caption(caption):
            parts = shlex.split(caption.strip())
            word = parts[1].lower() if len(parts) > 1 else "final"
            return self.KINDS.get(word, "AUTO")
        c = self.store.ch(ch)
        kind, c["next_kind"] = c["next_kind"] or "AUTO", None
        self.store.save()
        return kind

    def _photo(self, channel, user_name, message_id, filename, content_type, data, caption=""):
        """Any screenshot goes to the open draft of the night; the reply says what it was and shows what the match looks like now."""
        ch, actor = str(channel), f"discord:{user_name}"
        files = {"file": (filename, data, content_type or "image/png")}
        if self.is_photo_caption(caption) and shlex.split(caption.strip())[1:2] in (["quitar"], ["remove"]):
            return [t("photo_quitar_alone")]
        kind = self._photo_kind(ch, caption)
        try:
            before = None
            try:
                before = [e.get("kind") for e in self.api.get("/matches/drafts/open", date=self.day(ch)).get("evidence") or []]
            except ApiError as e:
                if e.status != 404:
                    raise
            d = self.api.write("POST", "/matches/drafts/open/image", actor, files=files,
                               params={"date": self.day(ch), "source": "DISCORD", "kind": kind})
            evidence = d.get("evidence") or []
            if before is not None and len(evidence) == len(before):
                if [e.get("kind") for e in evidence] != before:
                    return [t("photo_relabelled", kind=t("kind_roster" if kind == "ROSTER" else "kind_final"))]
                return [t("photo_again")]
            last = evidence[-1] if evidence else {}
            if not last.get("reader"):
                return [t("photo_stored")]
            out = [t("photo_roster" if last.get("kind") == "ROSTER" else "photo_final")]
            if d.get("payload") and d["payload"].get("players"):
                body, problems = S.finalize(S.normalize(d["payload"]))
                out.append(S.render(body) + (t("missing_inline", what=", ".join(problems)) if problems else ""))
            if d.get("conflicts"):
                out.append(t("photo_conflicts", list="\n".join("- " + x for x in d["conflicts"])))
            return ["\n".join(out)]
        except ApiError as e:
            return [t("api_said", status=e.status, detail=e.detail)]


def pct(x):
    return "-" if x is None else f"{round(x * 100)}%"


def fmt_matchup(m, a, b):
    t1, t2 = m["team1"], m["team2"]
    if not m["meetings"]:
        return t("mu_none", a=a, b=b)
    ch = m["winChance"]
    lines = [t("mu_title", a=a, b=b, n=m["meetings"]),
             t("mu_record", w1=m["team1Wins"], w2=m["team2Wins"]) + (t("mu_draws", d=m["draws"]) if m["draws"] else "")
             + t("mu_goals", g1=t1["goalsFor"], g2=t2["goalsFor"])
             + (t("mu_score", s=m["mostFrequentScore"]["score"]) if m.get("mostFrequentScore") else "")
             + (t("mu_last", d=m["lastMeeting"]) if m.get("lastMeeting") else ""),
             t("mu_chance", a=a, b=b, pa=pct(ch["team1"]), pb=pct(ch["team2"]), n=ch["basedOnMatches"]),
             t("mu_rates", r=pct(m["rosca"]["rate"]), s=pct(m["superRosca"]["rate"]), m=pct(m["mazapan"]["rate"]))]
    for n, tm in ((a, t1), (b, t2)):
        c = tm["colors"]
        lines.append(t("mu_colors", n=n, b=c["blue"], bw=c["blueWins"], o=c["orange"], ow=c["orangeWins"]))
    for n, tm in ((a, t1), (b, t2)):
        if tm.get("currentStreak"):
            lines.append(t("mu_streak", n=n, type=t("result_" + tm["currentStreak"]["type"]), len=tm["currentStreak"]["length"],
                           last=" ".join(r[0] for r in tm["lastResults"])))
    return "\n".join(lines)


def fmt_profile(tm, name):
    if not tm["matches"]:
        return t("pf_none", name=name)
    c = tm["colors"]
    return "\n".join([
        t("pf_head", name=name, m=tm["matches"], w=tm["wins"], l=tm["losses"], d=tm["draws"]),
        t("pf_body", gf=tm["goalsFor"], ga=tm["goalsAgainst"], rg=tm["roscasGiven"], rs=tm["roscasSuffered"], sr=tm["superRoscas"],
          mz=tm["mazapans"], cb=tm["comebackWins"]),
        t("pf_colors", b=c["blue"], bw=c["blueWins"], o=c["orange"], ow=c["orangeWins"]),
        t("pf_dates", first=tm["firstMatch"], last=tm["lastMatch"], form=" ".join(r[0] for r in tm["lastResults"]))])
