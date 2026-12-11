"""Regression tests for bugs found hunting through the bot: malformed input, API failures, long replies, concurrency, state file."""
import json
import os
import tempfile
import threading
import time
import unittest

import requests

from rlbot import state as S
from rlbot.api import ApiError
from rlbot.commands import Bot, Store, chunk
from tests.test_flow import FakeApi, make


def open_match(bot, blue="Hugo", orange="Krane"):
    bot.handle(5, 1, "m", "!nuevo"); bot.handle(5, 1, "m", f"!azul {blue}"); bot.handle(5, 1, "m", f"!naranja {orange}")


class Malformed(unittest.TestCase):
    def test_negative_stats_are_rejected(self):
        bot, api = make(); open_match(bot)
        for cmd in ("!goles Hugo -3", "!stats Hugo 1 -2", "!puntos Hugo -1"):
            self.assertIn("No entendi", bot.handle(5, 1, "m", cmd)[0], cmd)
        self.assertEqual(0, S.find(api.drafts[1]["payload"], "Hugo")["goals"])

    def test_stats_with_too_many_values_is_rejected(self):
        bot, _ = make(); open_match(bot)
        self.assertIn("No entendi", bot.handle(5, 1, "m", "!stats Hugo 1 2 3 4 5 6")[0])

    def test_bot_count_is_bounded(self):
        bot, api = make(); open_match(bot)
        for cmd in ("!bot azul 0", "!bot azul -2", "!bot azul 1000000000"):
            self.assertIn("No entendi", bot.handle(5, 1, "m", cmd)[0], cmd)
        self.assertEqual(2, len(api.drafts[1]["payload"]["players"]))
        self.assertIn("1 bot", bot.handle(5, 1, "m", "!bot azul")[0])

    def test_ganador_on_a_draw_is_refused_for_both_sides(self):
        bot, _ = make(); open_match(bot)
        bot.handle(5, 1, "m", "!marcador 0-0")
        for side in ("azul", "naranja"):
            self.assertIn("marcador", bot.handle(5, 1, "m", f"!ganador {side}")[0].lower(), side)

    def test_fecha_is_stored_normalised(self):
        bot, api = make()
        self.assertIn("No entendi", bot.handle(5, 1, "m", "!fecha manana")[0])
        bot.handle(5, 1, "m", "!fecha 2026-12-03")
        bot.handle(5, 1, "m", "!nuevo")
        self.assertEqual("2026-12-03", api.drafts[1]["matchDate"])

    def test_commands_that_need_a_name_or_both_sides_say_bad_args(self):
        bot, _ = make(); open_match(bot)
        for cmd in ("!equipo azul", "!finales", "!historial vs", "!historial Hugo vs", "!previa vs Krane", "!duelo vs", "!borrar abc",
                    "!marcador -1-2", "!marcador 3", "!modo 9v9", "!ganador", "!mvp", "!quitar", "!goles Hugo", "!stats"):
            out = bot.handle(5, 1, "m", cmd)
            self.assertEqual(1, len(out), cmd)
            self.assertIn("No entendi", out[0], cmd)

    def test_unbalanced_quotes_and_unicode_do_not_crash(self):
        bot, api = make(); bot.handle(5, 1, "m", "!nuevo")
        for cmd in ("!nota it's \"broken", "!azul O'Neil Ñandú", "!campeon ‮\U0001F680", "!Ñ", "!", "!   "):
            self.assertIsInstance(bot.handle(5, 1, "m", cmd), list, cmd)

    def test_double_ok_second_one_says_no_open_match(self):
        bot, _ = make(); open_match(bot); bot.handle(5, 1, "m", "!marcador 2-1")
        self.assertIn("Guardado", bot.handle(5, 1, "m", "!ok")[0])
        self.assertIn("No hay partido abierto", bot.handle(5, 1, "m", "!ok")[0])


class ApiFailures(unittest.TestCase):
    def test_network_errors_and_surprise_exceptions_still_get_a_reply(self):
        for exc in (requests.ConnectionError("down"), requests.Timeout("slow"), KeyError("x"), TypeError("y")):
            bot, api = make(); open_match(bot)

            def boom(path, **p):
                raise exc
            api.get = boom
            for cmd in ("!ver", "!partidos", "!previa Hugo vs Krane", "!resumen", "!duelo Hugo vs Krane", "!borradores"):
                out = bot.handle(5, 2, "x", cmd)
                self.assertEqual(1, len(out), (cmd, exc))
                self.assertTrue(out[0])
            api.write = lambda *a, **k: (_ for _ in ()).throw(exc)
            self.assertTrue(bot.handle(5, 1, "m", "!goles Hugo 1")[0])

    def test_server_error_reading_the_draft_does_not_forget_it(self):
        bot, api = make(); open_match(bot)
        real = api.get

        def flaky(path, **p):
            if path.startswith("/matches/drafts/"):
                raise ApiError(500, "boom")
            return real(path, **p)
        api.get = flaky
        self.assertIn("500", bot.handle(5, 1, "m", "!goles Hugo 1")[0])
        api.get = real
        # the server still has the same open draft and the failed read did not start a second one
        self.assertEqual([c for c in api.calls if c[1] == "/matches/drafts/open" and c[0] == "POST"].__len__(), 1)

    def test_photo_with_network_error_replies(self):
        bot, api = make()
        api.write = lambda *a, **k: (_ for _ in ()).throw(requests.ConnectionError("down"))
        out = bot.photo(5, 1, "m", 10, "a.png", "image/png", b"x")
        self.assertEqual(1, len(out))

    def test_photo_too_big_and_read_only_user(self):
        bot, api = make()
        self.assertIn("pesa", bot.photo(5, 1, "m", 10, "a.png", "image/png", b"x" * (10 * 1024 * 1024 + 1))[0])
        self.assertIn("Solo puedo", bot.photo(5, 2, "m", 10, "a.png", "image/png", b"x")[0])
        self.assertEqual([], [c for c in api.calls if c[0] != "GET"])


class LongReplies(unittest.TestCase):
    def test_chunk_splits_on_lines_and_keeps_everything(self):
        text = "\n".join(f"line {i} " + "x" * 50 for i in range(200))
        parts = chunk(text)
        self.assertTrue(len(parts) > 1)
        self.assertTrue(all(len(p) <= 1900 for p in parts))
        self.assertEqual(text, "\n".join(parts))
        self.assertEqual(["a" * 1900, "a" * 100], chunk("a" * 2000))      # one giant line is cut, never dropped

    def test_long_reply_is_split_by_handle(self):
        bot, api = make(); open_match(bot)
        api.get_orig = api.get
        rows = [{"id": i, "status": "PENDING", "matchDate": "2026-12-10", "source": "DISCORD"} for i in range(200)]
        real = api.get
        api.get = lambda path, **p: rows if path == "/matches/drafts" else real(path, **p)
        out = bot.handle(5, 2, "x", "!borradores")
        self.assertTrue(len(out) > 1 and all(len(m) <= 1900 for m in out))
        self.assertEqual(200, sum(len(m.splitlines()) for m in out))

    def test_long_note_is_not_lost_in_ver(self):
        bot, _ = make(); open_match(bot)
        bot.handle(5, 1, "m", "!nota " + "palabra " * 600)
        out = bot.handle(5, 1, "m", "!ver")
        self.assertTrue(all(len(m) <= 1900 for m in out))
        self.assertIn("palabra", out[-1])


class Concurrency(unittest.TestCase):
    def test_two_simultaneous_edits_do_not_lose_updates(self):
        bot, api = make(); open_match(bot, "Hugo", "Krane")
        real = api.get

        def slow(path, **p):
            r = real(path, **p)
            if path.startswith("/matches/drafts/"):
                time.sleep(0.05)
            return r
        api.get = slow
        ts = [threading.Thread(target=bot.handle, args=(5, 1, "m", c)) for c in ("!goles Hugo 3", "!goles Krane 4")]
        [x.start() for x in ts]; [x.join() for x in ts]
        p = api.drafts[1]["payload"]
        self.assertEqual((3, 4), (S.find(p, "Hugo")["goals"], S.find(p, "Krane")["goals"]))


class StateFile(unittest.TestCase):
    def path(self):
        return os.path.join(tempfile.mkdtemp(), "state.json")

    def test_corrupt_or_wrong_shape_file_starts_empty(self):
        for content in ("{not json", "[]", "null", "42", '{"5": 3}', '{"5": {"draft": 7}}', "\xff\xfe"):
            p = self.path()
            open(p, "wb").write(content.encode("latin-1"))
            st = Store(p)
            c = st.ch(5)
            self.assertEqual([], c["saved"], content)
            self.assertEqual([], c["here"], content)
            self.assertIn("guests", c)

    def test_save_is_atomic_and_roundtrips(self):
        p = self.path()
        st = Store(p); st.ch(5)["here"].append("Hugo"); st.save()
        self.assertEqual(["Hugo"], json.load(open(p))["5"]["here"])
        self.assertEqual(["state.json"], os.listdir(os.path.dirname(p)))   # no tmp file left behind
        self.assertEqual(["Hugo"], Store(p).ch(5)["here"])


if __name__ == "__main__":
    unittest.main()


class Attendance(unittest.TestCase):
    def test_here_ignores_case_and_alias_duplicates(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!aqui Hugo hugo HUGO pp Pepe")
        out = bot.handle(5, 1, "m", "!quienes")[0]
        self.assertEqual(1, out.lower().count("hugo"))
        self.assertEqual(1, out.count("Pepe"))        # pp is the alias of Pepe

    def test_guest_already_here_is_not_listed_twice(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!aqui Hugo")
        bot.handle(5, 1, "m", "!invitado hugo Rafa")
        out = bot.handle(5, 1, "m", "!quienes")[0]
        self.assertEqual(1, out.lower().count("hugo"))
        self.assertIn("Rafa", out)

    def test_seva_removes_whatever_the_case(self):
        bot, _ = make()
        bot.handle(5, 1, "m", "!aqui Hugo Krane")
        bot.handle(5, 1, "m", "!seva HUGO")
        out = bot.handle(5, 1, "m", "!quienes")[0]
        self.assertNotIn("Hugo", out)
        self.assertIn("Krane", out)


class SessionDay(unittest.TestCase):
    def test_games_after_midnight_belong_to_thursday(self):
        from datetime import datetime
        from zoneinfo import ZoneInfo
        from rlbot.commands import session_day
        mx = ZoneInfo("America/Mexico_City")
        self.assertEqual("2026-12-10", session_day(datetime(2026, 12, 10, 22, 30, tzinfo=mx)))   # Thursday 22:30
        self.assertEqual("2026-12-10", session_day(datetime(2026, 12, 11, 1, 30, tzinfo=mx)))    # Friday 01:30 is still Thursday's night
        self.assertEqual("2026-12-11", session_day(datetime(2026, 12, 11, 6, 30, tzinfo=mx)))    # Friday morning is a new day
        utc = ZoneInfo("UTC")                                                                    # the container clock: 04:30 UTC = 22:30 in Mexico City
        self.assertEqual("2026-12-10", session_day(datetime(2026, 12, 11, 4, 30, tzinfo=utc)))


class PhotoFlow(unittest.TestCase):
    def test_roster_photo_then_final_photo_share_one_draft(self):
        bot, api = make()
        api.kind = "ROSTER"
        self.assertIn("inicio", bot.photo(5, 1, "m", 10, "a.png", "image/png", b"start")[0])
        api.kind = "SCOREBOARD"
        self.assertIn("final", bot.photo(5, 1, "m", 11, "b.png", "image/png", b"end")[0])
        self.assertEqual(1, len(api.drafts))
        self.assertEqual(["ROSTER", "SCOREBOARD"], [e["kind"] for e in api.drafts[1]["evidence"]])

    def test_same_photo_twice_is_reported_and_not_added(self):
        bot, api = make()
        bot.photo(5, 1, "m", 10, "a.png", "image/png", b"same")
        self.assertIn("ya estaba", bot.photo(5, 1, "m", 11, "a.png", "image/png", b"same")[0])
        self.assertEqual(1, len(api.drafts[1]["evidence"]))

    def test_conflicts_from_the_server_are_shown(self):
        bot, api = make()
        orig = api.write
        def w(method, path, actor, **kw):
            d = orig(method, path, actor, **kw)
            if path.endswith("/image"):
                d["conflicts"] = ["Mayin side: typed ORANGE, scoreboard BLUE"]
            return d
        api.write = w
        self.assertIn("Mayin side", bot.photo(5, 1, "m", 10, "a.png", "image/png", b"x")[0])

    def test_typing_after_a_photo_only_sends_what_changed(self):
        bot, api = make()
        bot.photo(5, 1, "m", 10, "a.png", "image/png", b"x")
        api.drafts[1]["payload"] = {"playedOn": "2026-12-10", "blueScore": 3, "orangeScore": 1, "players": []}
        bot.handle(5, 1, "m", "!modo 2v2")
        patch = [c for c in api.calls if c[0] == "PATCH"][-1][2]
        self.assertNotIn("blueScore", patch)
        self.assertNotIn("orangeScore", patch)


class PhotoCommands(unittest.TestCase):
    def kinds(self, api):
        return [c[1] for c in api.calls if c[1] == "/matches/drafts/open/image"]

    def last_kind(self, api):
        return api.drafts[1]["evidence"][-1]["kind"]

    def test_foto_inicio_applies_to_the_next_photo_only(self):
        bot, api = make()
        self.assertIn("foto de inicio", bot.handle(5, 1, "m", "!foto inicio")[0])
        bot.photo(5, 1, "m", 10, "a.png", "image/png", b"one")
        self.assertEqual("ROSTER", self.last_kind(api))
        api.kind = "SCOREBOARD"
        bot.photo(5, 1, "m", 11, "b.png", "image/png", b"two")
        self.assertEqual("SCOREBOARD", self.last_kind(api))

    def test_foto_alone_means_final(self):
        bot, api = make()
        self.assertIn("foto final", bot.handle(5, 1, "m", "!foto")[0])
        api.kind = "ROSTER"       # what AUTO would have said; the explicit word wins
        bot.photo(5, 1, "m", 10, "a.png", "image/png", b"one")
        self.assertEqual("SCOREBOARD", self.last_kind(api))

    def test_caption_with_the_photo_sets_its_kind_and_is_not_run_as_a_command(self):
        bot, api = make()
        bot.photo(5, 1, "m", 10, "a.png", "image/png", b"one", "!foto inicio")
        self.assertEqual("ROSTER", self.last_kind(api))
        self.assertTrue(bot.is_photo_caption("!foto inicio"))
        self.assertFalse(bot.is_photo_caption("!ver"))
        self.assertIsNone(bot.store.ch("5")["next_kind"])

    def test_foto_quitar_removes_the_last_photo_and_fotos_lists(self):
        bot, api = make()
        bot.photo(5, 1, "m", 10, "a.png", "image/png", b"one")
        api.kind = "SCOREBOARD"
        bot.photo(5, 1, "m", 11, "b.png", "image/png", b"two")
        self.assertIn("2.", bot.handle(5, 2, "x", "!fotos")[0])
        self.assertIn("Quedan 1", bot.handle(5, 1, "m", "!foto quitar")[0])
        self.assertEqual(1, len(api.drafts[1]["evidence"]))
        bot.handle(5, 1, "m", "!foto quitar")
        self.assertIn("no tiene fotos", bot.handle(5, 1, "m", "!foto quitar")[0])

    def test_foto_with_a_wrong_word_is_a_usage_error(self):
        bot, _ = make()
        self.assertIn("No entendi", bot.handle(5, 1, "m", "!foto lado")[0])

    def test_reply_after_the_photo_shows_the_match(self):
        bot, api = make()
        orig = api.write
        def w(method, path, actor, **kw):
            d = orig(method, path, actor, **kw)
            if path.endswith("/image"):
                d["payload"] = {"playedOn": "2026-12-10", "blueScore": 2, "orangeScore": 1, "mode": "1V1",
                                "players": [{"playerName": "Hugo", "side": "BLUE", "goals": 2}, {"playerName": "Krane", "side": "ORANGE", "goals": 1}]}
            return d
        api.write = w
        api.kind = "SCOREBOARD"
        out = bot.photo(5, 1, "m", 10, "a.png", "image/png", b"x")[0]
        self.assertIn("Hugo", out)
        self.assertIn("Krane", out)


class SideEdits(unittest.TestCase):
    def test_plus_and_minus_edit_a_side_without_retyping(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!azul Hugo Pp")
        bot.handle(5, 1, "m", "!azul +Fabri -Pp")
        names = [p["playerName"] for p in api.drafts[1]["payload"]["players"] if p["side"] == "BLUE"]
        self.assertEqual(["Hugo", "Fabri"], names)

    def test_mixing_signed_and_plain_names_is_refused(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!azul Hugo")
        self.assertIn("No entendi", bot.handle(5, 1, "m", "!azul +Pp Fabri")[0])


class OkSources(unittest.TestCase):
    def test_ok_says_where_the_data_came_from(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!azul Hugo"); bot.handle(5, 1, "m", "!naranja Krane"); bot.handle(5, 1, "m", "!marcador 1-0")
        api.drafts[1]["sources"] = ["typed", "scoreboard"]
        api.drafts[1]["conflicts"] = ["x"]
        out = bot.handle(5, 1, "m", "!ok")[0]
        self.assertIn("lo que escribieron", out)
        self.assertIn("la foto final", out)
        self.assertIn("Diferencias detectadas: 1", out)


class BugHunt(unittest.TestCase):
    def test_two_bots_on_a_side_survive_rebuilding_the_side(self):
        from rlbot import state as S
        p = S.blank("2026-12-10")
        p["players"] = [S.new_player("A", "BLUE"), S.new_player("Bot", "BLUE", True), S.new_player("Bot", "BLUE", True)]
        q = S.set_side(p, "BLUE", ["A", "B"])
        self.assertEqual(2, sum(1 for x in q["players"] if x["bot"]))
        self.assertEqual(4, len(q["players"]))

    def test_a_player_without_a_side_does_not_crash_ver(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!azul Hugo"); bot.handle(5, 1, "m", "!naranja Krane")
        api.drafts[1]["payload"]["players"].append({"playerName": "Ghost"})
        self.assertNotIn("Algo fallo", bot.handle(5, 1, "m", "!ver")[0])

    def test_an_open_draft_of_another_day_is_named_not_orphaned(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!azul Hugo")
        bot.handle(5, 1, "m", "!fecha 2026-12-11") if False else None
        bot.store.ch("5")["day"] = "2026-12-11"      # the night moved on without the draft
        out = bot.handle(5, 1, "m", "!azul Pp")[0]
        self.assertIn("otro dia", out)
        self.assertEqual(1, len([c for c in api.calls if c[0] == "POST" and c[1] == "/matches/drafts/open"]))   # no second draft

    def test_fecha_moves_the_open_draft_with_the_night(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!azul Hugo")
        bot.handle(5, 1, "m", "!fecha 2026-12-11")
        self.assertEqual("2026-12-11", api.drafts[1]["matchDate"])
        self.assertNotIn("otro dia", bot.handle(5, 1, "m", "!azul Hugo Pp")[0])

    def test_cancelar_finds_a_draft_of_another_day(self):
        bot, api = make()
        bot.handle(5, 1, "m", "!azul Hugo")
        bot.store.ch("5")["day"] = "2026-12-11"
        self.assertIn("descart", bot.handle(5, 1, "m", "!cancelar")[0].lower())
        self.assertEqual("DISCARDED", api.drafts[1]["status"])

    def test_foto_quitar_as_a_caption_does_not_upload_the_picture(self):
        bot, api = make()
        out = bot.photo(5, 1, "m", 10, "a.png", "image/png", b"x", "!foto quitar")
        self.assertIn("sin adjuntar", out[0])
        self.assertEqual([], [c for c in api.calls if c[1] == "/matches/drafts/open/image"])

    def test_same_picture_with_another_kind_is_relabelled_not_ignored(self):
        bot, api = make()
        api.kind = "SCOREBOARD"
        bot.photo(5, 1, "m", 10, "a.png", "image/png", b"same")
        orig = api.write
        def w(method, path, actor, **kw):
            d = orig(method, path, actor, **kw)
            if path.endswith("/image"):
                for e in d["evidence"]:
                    e["kind"] = "ROSTER"          # the server relabelled the duplicate
            return d
        api.write = w
        self.assertIn("ahora cuenta", bot.photo(5, 1, "m", 11, "a.png", "image/png", b"same", "!foto inicio")[0])
