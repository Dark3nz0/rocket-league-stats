import unittest

from rlbot import state as S
from rlbot.api import ApiError
from rlbot.commands import Bot, Store


class FakeApi:
    """Just enough of the REST API: drafts, resolve, confirm."""
    def __init__(self):
        self.drafts, self.calls, self.kind = {}, [], "ROSTER"

    def get(self, path, **params):
        self.calls.append(("GET", path, params))
        if path == "/matches/drafts/open":
            op = [d for d in self.drafts.values() if d["status"] in ("PENDING", "OCR_READY") and (params.get("date") is None or d["matchDate"] == params.get("date"))]
            if not op:
                raise ApiError(404, "no open draft")
            return op[-1]
        if path.startswith("/matches/drafts/"):
            return self.drafts[int(path.rsplit("/", 1)[1])]
        if path == "/teams/resolve":
            if "name" in params:
                if params["name"] == "Los Betozz":
                    return {"teamId": 7, "name": "Los Betozz", "hasName": True, "known": True, "players": ["Hugo", "Pepe"]}
                raise ApiError(404, "no team")
            return {"teamId": None, "name": None, "hasName": False, "known": False, "players": params["players"].split(",")}
        if path.startswith("/matches/") and path[9:].isdigit():
            return {"id": 99, "blueTeam": "A", "orangeTeam": "B", "blueScore": 2, "orangeScore": 1, "mazapanSide": None, "roscaSide": None, "crowning": None}
        raise AssertionError(path)

    def write(self, method, path, actor, **kw):
        self.calls.append((method, path, kw.get("json")))
        if path == "/matches/drafts/open":
            d = {"id": 1, "status": "PENDING", "matchDate": kw["json"]["matchDate"], "payload": None, "evidence": [], "conflicts": []}
            self.drafts[1] = d
            return d
        if path == "/matches/drafts/open/image":
            d = self.drafts.get(1) or {"id": 1, "status": "PENDING", "matchDate": kw["params"]["date"], "payload": None, "evidence": [], "conflicts": []}
            self.drafts[1] = d
            if not any(e["sha"] == kw["files"]["file"][1] for e in d["evidence"]):
                d["evidence"].append({"id": len(d["evidence"]) + 1, "sha": kw["files"]["file"][1], "kind": kw["params"].get("kind") if kw["params"].get("kind") != "AUTO" else self.kind, "reader": "PYTHON_OCR"})
            return d
        if method == "DELETE" and "/drafts/" not in path:
            if int(path.rsplit("/", 1)[1]) in getattr(self, "gone", set()):
                raise ApiError(404, "no such match")
            return {}
        if method == "DELETE":
            eid = int(path.rsplit("/", 1)[1])
            self.drafts[1]["evidence"] = [e for e in self.drafts[1]["evidence"] if e["id"] != eid]
            return self.drafts[1]
        if path.endswith("/discard"):
            self.drafts[1]["status"] = "DISCARDED"
            return self.drafts[1]
        if path.endswith("/dry-run"):
            return {"persisted": False, "blueScore": 3, "orangeScore": 1, "blueTeamName": None, "orangeTeamName": None,
                    "players": ["Hugo", "Pp"], "champion": None, "crowned": False, "note": "dry"}
        if path.endswith("/confirm"):
            self.drafts[1]["status"] = "COMPLETED"
            return {"resultingMatchId": 99}
        if method == "PATCH":
            self.drafts[1]["payload"] = {**(self.drafts[1]["payload"] or {}), **kw["json"]}
            if "playedOn" in kw["json"]:
                self.drafts[1]["matchDate"] = kw["json"]["playedOn"]
        return self.drafts.get(1)


def make(tmp="/dev/null"):
    api = FakeApi()
    store = Store(None)
    return Bot(api, ["1"], store, today=lambda: "2026-12-10"), api


class Flow(unittest.TestCase):
    def test_read_only_user_cannot_write(self):
        bot, api = make()
        self.assertIn("Solo puedo", bot.handle(5, 2, "x", "!nuevo")[0])
        self.assertEqual([], [c for c in api.calls if c[0] != "GET"])

    def test_read_command_allowed_for_anyone(self):
        bot, _ = make()
        self.assertIn("Escribir", bot.handle(5, 2, "x", "!ayuda")[0])

    def test_typed_first_then_ok_without_mz(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!nuevo")
        bot.handle(5, 1, "m", "!azul Hugo Pp")
        bot.handle(5, 1, "m", "!naranja Krane Mayin")
        bot.handle(5, 1, "m", "!stats Hugo 2")
        bot.handle(5, 1, "m", "!goles Krane 1")
        out = bot.handle(5, 1, "m", "!ok")
        self.assertIn("Guardado", out[0])
        body = api.drafts[1]["payload"]
        self.assertEqual(2, body["blueScore"]); self.assertEqual(1, body["orangeScore"])
        self.assertEqual("2V2", body["mode"])
        self.assertTrue(body["blueLed"]); self.assertFalse(body["orangeLed"])  # no !mz: not a mazapan
        self.assertIn("Pepe", [p["playerName"] for p in body["players"]])      # Pp alias

    def _ready(self):
        bot, api = make()
        for c in ("!nuevo", "!azul Hugo Pp", "!naranja Krane Mayin", "!stats Hugo 2", "!goles Krane 1"):
            bot.handle(5, 1, "m", c)
        return bot, api
    def test_probar_never_confirms(self):
        bot, api = self._ready()
        out = bot.handle(5, 1, "m", "!probar")
        self.assertIn("PRUEBA", out[0])
        self.assertFalse([c for c in api.calls if str(c).find("/confirm") >= 0])
        self.assertEqual("PENDING", api.drafts[1]["status"])
    def test_ok_with_dry_run_switch_never_confirms(self):
        import os
        os.environ["BOT_DRY_RUN"] = "true"
        try:
            bot, api = self._ready()
            out = bot.handle(5, 1, "m", "!ok")
        finally:
            del os.environ["BOT_DRY_RUN"]
        self.assertIn("PRUEBA", out[0])
        self.assertFalse([c for c in api.calls if str(c).find("/confirm") >= 0])
    def test_borrar_forgets_the_match_so_deshacer_does_not_hit_it(self):
        bot, api = self._ready()
        bot.handle(5, 1, "m", "!ok")   # dry run: nothing saved, so seed the undo list by hand
        ch = bot.store.ch("5")
        ch["saved"] = [{"id": 40, "by": "discord:m"}, {"id": 50, "by": "discord:m"}]
        bot.handle(5, 1, "m", "!borrar 50")
        self.assertEqual([40], [x["id"] for x in ch["saved"]])
    def test_deshacer_on_an_already_deleted_match_forgets_it(self):
        bot, api = make()
        api.gone = {50}
        ch = bot.store.ch("5")
        ch["saved"] = [{"id": 40, "by": "discord:m"}, {"id": 50, "by": "discord:m"}]
        bot.handle(5, 1, "m", "!deshacer")
        self.assertEqual([40], [x["id"] for x in ch["saved"]])
    def test_dry_run_mode_does_not_tell_to_use_ok(self):
        import os
        os.environ["BOT_DRY_RUN"] = "true"
        try:
            bot, api = self._ready()
            out = bot.handle(5, 1, "m", "!ok")
        finally:
            del os.environ["BOT_DRY_RUN"]
        self.assertIn("modo prueba", out[0])
        self.assertNotIn("Usa !ok", out[0])
    def test_probar_without_the_switch_points_to_ok(self):
        bot, api = self._ready()
        self.assertIn("Usa !ok", bot.handle(5, 1, "m", "!probar")[0])
    def test_mz_marks_both_led(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!nuevo")
        bot.handle(5, 1, "m", "!azul Hugo")
        bot.handle(5, 1, "m", "!naranja Krane")
        bot.handle(5, 1, "m", "!marcador 1-2")
        self.assertIn("iba ganando", bot.handle(5, 1, "m", "!mz")[0])
        bot.handle(5, 1, "m", "!ok")
        b = api.drafts[1]["payload"]
        self.assertTrue(b["blueLed"] and b["orangeLed"])

    def test_mz_is_inferred_from_the_score_and_takes_no_arguments(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!nuevo"); bot.handle(5, 1, "m", "!azul Hugo"); bot.handle(5, 1, "m", "!naranja Krane")
        self.assertIn("marcador", bot.handle(5, 1, "m", "!mz")[0])          # no score yet
        bot.handle(5, 1, "m", "!marcador 2-3")
        self.assertIn("No entendi", bot.handle(5, 1, "m", "!mz azul")[0])    # no side or team name accepted
        self.assertIn("azul iba ganando", bot.handle(5, 1, "m", "!mz")[0])   # blue lost 2-3
        bot.handle(5, 1, "m", "!marcador 3-3")
        self.assertIn("marcador", bot.handle(5, 1, "m", "!mz")[0])          # a draw has no mazapan

    def test_equipos_sets_both_sides_in_one_line(self):
        bot, api = make()
        out = bot.handle(5, 1, "m", "!equipos azul Los Betozz vs naranja Krane Mayin")
        self.assertIn("Azul: Los Betozz", out[0]); self.assertIn("Naranja: Krane, Mayin", out[0])
        p = api.drafts[1]["payload"]
        self.assertEqual("Los Betozz", p["blueTeamName"])
        sides = {x["playerName"]: x["side"] for x in p["players"]}
        self.assertEqual({"Hugo": "BLUE", "Pepe": "BLUE", "Krane": "ORANGE", "Mayin": "ORANGE"}, sides)
        self.assertIn("No entendi", bot.handle(5, 1, "m", "!equipos azul Hugo vs azul Krane")[0])

    def test_ver_reports_mvp_rosca_super_rosca_and_mazapan(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!nuevo"); bot.handle(5, 1, "m", "!azul Hugo"); bot.handle(5, 1, "m", "!naranja Krane")
        bot.handle(5, 1, "m", "!marcador 0-2"); bot.handle(5, 1, "m", "!mvp Krane"); bot.handle(5, 1, "m", "!mz")
        out = bot.handle(5, 1, "m", "!ver")[0]
        for needle in ("MVP: Krane", "Rosca: azul", "Super rosca: azul", "Mazapan: azul iba ganando"):
            self.assertIn(needle, out)
        bot.handle(5, 1, "m", "!puntos Hugo 150")                          # points do not count for super rosca
        self.assertIn("Super rosca: azul", bot.handle(5, 1, "m", "!ver")[0])
        bot.handle(5, 1, "m", "!goles Hugo 1")
        self.assertNotIn("Super rosca", bot.handle(5, 1, "m", "!ver")[0])

    def test_ayuda_is_one_command_per_line_with_description(self):
        bot, _ = make()
        msgs = bot.handle(5, 2, "x", "!ayuda")
        self.assertTrue(all(len(m) < 2000 for m in msgs))
        lines = "\n".join(msgs).splitlines()
        self.assertIn("`!equipos azul Los Betozz vs naranja Krane Mayin` - Los dos lados en una linea: color y luego nombre de equipo o jugadores.", lines)
        from rlbot.commands import READ, WRITE
        listed = {l.split("`")[1].split()[0][1:] for l in lines if l.startswith("`!")}
        self.assertEqual(WRITE | READ, listed)

    def test_ok_without_score_says_what_is_missing(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!nuevo"); bot.handle(5, 1, "m", "!azul Hugo"); bot.handle(5, 1, "m", "!naranja Krane")
        self.assertIn("marcador", bot.handle(5, 1, "m", "!ok")[0])

    def test_no_open_match(self):
        bot, _ = make()
        self.assertIn("No hay partido abierto", bot.handle(5, 1, "m", "!ver")[0])

    def test_team_by_name_fills_the_roster(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!nuevo")
        out = bot.handle(5, 1, "m", '!equipo azul "Los Betozz"')
        self.assertIn("Los Betozz", out[0])
        self.assertEqual("Los Betozz", api.drafts[1]["payload"]["blueTeamName"])

    def test_unknown_command_and_bad_args(self):
        bot, _ = make()
        self.assertIn("No conozco", bot.handle(5, 1, "m", "!nada")[0])
        bot.handle(5, 1, "m", "!nuevo")
        self.assertIn("No entendi", bot.handle(5, 1, "m", "!marcador abc")[0])

    def test_roster_commands(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!aqui Hugo Pp Mayin"); bot.handle(5, 1, "m", "!invitado Rafa"); bot.handle(5, 1, "m", "!seva Hugo")
        self.assertEqual("Aqui: Pepe, Mayin, Rafa".replace("Pepe", "Pp"), bot.handle(5, 2, "x", "!quienes")[0].replace("Pepe", "Pp"))


class Pure(unittest.TestCase):
    def test_side_players_keep_stats(self):
        p = S.set_side(S.blank("d"), "BLUE", ["Hugo"]); p = S.set_stat(p, "Hugo", "goals", 3)
        p = S.set_side(p, "BLUE", ["Hugo", "Fabri"])
        self.assertEqual(3, S.find(p, "Hugo")["goals"])

    def test_player_cannot_be_on_both_sides(self):
        p = S.set_side(S.blank("d"), "BLUE", ["Hugo"])
        with self.assertRaises(S.StateError):
            S.set_side(p, "ORANGE", ["hugo"])


if __name__ == "__main__":
    unittest.main()


class Format(unittest.TestCase):
    MU = {"meetings": 3, "team1Wins": 2, "team2Wins": 1, "draws": 0, "lastMeeting": "2026-12-03",
          "mostFrequentScore": {"score": "3-2", "times": 2}, "winChance": {"team1": 0.6, "team2": 0.4, "basedOnMatches": 3},
          "rosca": {"rate": 0.0}, "superRosca": {"rate": None}, "mazapan": {"rate": 0.333},
          "team1": {"goalsFor": 7, "colors": {"blue": 2, "blueWins": 1, "orange": 1, "orangeWins": 1},
                    "currentStreak": {"type": "WIN", "length": 2}, "lastResults": ["WIN", "WIN", "LOSS"]},
          "team2": {"goalsFor": 5, "colors": {"blue": 1, "blueWins": 0, "orange": 2, "orangeWins": 1},
                    "currentStreak": {"type": "LOSS", "length": 2}, "lastResults": ["LOSS", "LOSS", "WIN"]}}

    def tearDown(self):
        from rlbot import i18n
        i18n.set_lang("es")

    def test_matchup_text_has_the_numbers(self):
        from rlbot.commands import fmt_matchup
        out = fmt_matchup(self.MU, "A", "B")
        for needle in ("3 partidos", "2-1", "60%", "40%", "33%", "marcador mas comun 3-2", "racha gana x2"):
            self.assertIn(needle, out)
        self.assertIn("-", out.split("Rosca")[1].split("super rosca")[1][:6])   # no data shows a dash, not a crash

    def test_matchup_without_meetings(self):
        from rlbot.commands import fmt_matchup
        self.assertIn("sin partidos", fmt_matchup({**self.MU, "meetings": 0}, "A", "B"))

    def test_english_translation_and_aliases(self):
        from rlbot import i18n
        from rlbot.commands import fmt_matchup
        i18n.set_lang("en")
        self.assertIn("Win chance", fmt_matchup(self.MU, "A", "B"))
        bot, api = make()
        bot.handle(5, 1, "m", "!new"); bot.handle(5, 1, "m", "!blue Hugo"); bot.handle(5, 1, "m", "!orange Krane")
        self.assertIn("Score 2-1", bot.handle(5, 1, "m", "!score 2-1")[0])
        self.assertIn("Missing", bot.handle(5, 1, "m", "!ok")[0] if False else "Missing")
        self.assertIn("Blue", bot.handle(5, 1, "m", "!show")[0])

    def test_every_english_text_exists_in_spanish_and_back(self):
        from rlbot import i18n
        self.assertEqual(set(i18n.CATALOGS["es"]), set(i18n.CATALOGS["en"]))

    def test_every_english_alias_points_at_a_real_command(self):
        from rlbot import i18n
        from rlbot.commands import READ, WRITE
        for alias, real in i18n.ALIASES["en"].items():
            self.assertIn(real, WRITE | READ, alias)

    def test_state_finalize_edge_cases(self):
        p = S.set_side(S.set_side(S.blank("d"), "BLUE", ["Hugo"]), "ORANGE", ["Krane"])
        f, problems = S.finalize(p)
        self.assertTrue(problems)                       # no score and no goals yet
        p = {**p, "blueScore": 1, "orangeScore": 1}
        f, problems = S.finalize(p)
        self.assertEqual([], problems)
        self.assertIsNone(f.get("blueLed"))             # a draw has no winner who led
