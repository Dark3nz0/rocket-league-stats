import unittest

from rlbot import state as S
from rlbot.api import ApiError
from rlbot.commands import Bot, Store


class FakeApi:
    """Just enough of the REST API: drafts, resolve, confirm."""
    def __init__(self):
        self.drafts, self.calls = {}, []

    def get(self, path, **params):
        self.calls.append(("GET", path, params))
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
        if path == "/matches/drafts":
            d = {"id": 1, "status": "OCR_READY", "matchDate": kw["json"]["matchDate"], "payload": kw["json"]["payload"]}
            self.drafts[1] = d
            return d
        if path.endswith("/confirm"):
            self.drafts[1]["status"] = "COMPLETED"
            return {"resultingMatchId": 99}
        if method == "PATCH":
            self.drafts[1]["payload"] = {**(self.drafts[1]["payload"] or {}), **kw["json"]}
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

    def test_mz_marks_both_led(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!nuevo")
        bot.handle(5, 1, "m", "!azul Hugo")
        bot.handle(5, 1, "m", "!naranja Krane")
        bot.handle(5, 1, "m", "!marcador 1-2")
        self.assertIn("iba ganando", bot.handle(5, 1, "m", "!mz azul")[0])
        bot.handle(5, 1, "m", "!ok")
        b = api.drafts[1]["payload"]
        self.assertTrue(b["blueLed"] and b["orangeLed"])

    def test_mz_on_the_winner_is_refused(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!nuevo"); bot.handle(5, 1, "m", "!azul Hugo"); bot.handle(5, 1, "m", "!naranja Krane")
        bot.handle(5, 1, "m", "!marcador 3-0")
        self.assertIn("gano", bot.handle(5, 1, "m", "!mz azul")[0])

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
