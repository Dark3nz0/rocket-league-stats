"""The strategy seam: the parser works with any engine that returns TextBox lists, and the registry picks by name."""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from ocr_engine.engines.base import OcrEngine
from ocr_engine.engines import registry
from ocr_engine.cli import read_photo
from ocr_engine.types import TextBox


def box(text, x, y, w=30, h=12):
    return TextBox(text, x, y - h / 2, x + w, y + h / 2)


class FakeEngine(OcrEngine):
    """A scoreboard as text boxes: ORANGE (winner) with 1 row, BLUE with 1 row."""
    name = "fake"

    def read(self, image_path):
        out = [box("GANADOR", 180, 190), box("NARANJA", 180, 210, 60)]
        for t, x in (("PUNTAJE", 350), ("GOLES", 400), ("ASISTENCIAS", 440), ("PARADAS", 490), ("TIROS", 540)):
            out.append(box(t, x, 210))
        out += [box("alice", 200, 240), box("SOME TITLE", 200, 254), *[box(v, x, 240) for v, x in
                (("200", 350), ("2", 400), ("0", 450), ("1", 495), ("3", 540))]]
        out += [box("AZUL", 180, 300, 40)] + [box(t, x, 300) for t, x in (("PUNTAJE", 350), ("GOLES", 400), ("ASISTENCIAS", 440), ("PARADAS", 490), ("TIROS", 540))]
        out += [box("bob", 200, 330), box("OTHER TITLE", 200, 344), *[box(v, x, 330) for v, x in
                (("90", 350), ("0", 400), ("1", 450), ("0", 495), ("1", 540))]]
        return out


class Seam(unittest.TestCase):
    def test_parser_is_engine_independent(self):
        d = read_photo("ignored.jpg", FakeEngine())
        self.assertEqual(d["mode"], None)  # 1 row per side is not a known mode
        self.assertEqual((d["blueScore"], d["orangeScore"]), (0, 2))   # team score = goals of its rows
        by = {p["playerName"]: p for p in d["players"]}
        self.assertEqual(by["alice"]["side"], "ORANGE")
        self.assertEqual((by["alice"]["goals"], by["alice"]["saves"], by["alice"]["shots"]), (2, 1, 3))
        self.assertTrue(by["alice"]["mvp"])            # top points of the winning team (GANADOR label)
        self.assertFalse(by["bob"]["mvp"])
        self.assertFalse(by["alice"]["bot"])

    def test_unread_cell_reports_where_to_look(self):
        class Missing(FakeEngine):
            def read(self, image_path):
                return [b for b in super().read(image_path) if not (b.text == "1" and b.x0 > 480 and b.cy < 250)]   # alice's saves
        d = read_photo("ignored.jpg", Missing(), reread=False)
        alice = next(p for p in d["players"] if p["playerName"] == "alice")
        self.assertIn("saves", alice["unread"])
        x, y = alice["unread"]["saves"]
        self.assertTrue(480 < x < 520 and 230 < y < 250)

    def test_digit_model_fills_and_corrects(self):
        import tempfile
        import cv2
        import numpy as np
        from ocr_engine.digits import verify

        class Reader:
            def read(self, crop):
                return ("7", 0.95)
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "x.png")
            cv2.imwrite(path, np.full((600, 800, 3), 200, np.uint8))
            draft = {"players": [{"goals": 1, "saves": 0, "at": {"goals": (300.0, 300.0), "saves": (400.0, 300.0)}, "unread": {"saves": (400.0, 300.0)}}]}
            r = verify(draft, path, Reader())
        self.assertEqual(draft["players"][0]["goals"], 7)      # read by the engine, digit model sure and different: replaced
        self.assertEqual(draft["players"][0]["saves"], 7)      # unread: filled
        self.assertEqual(r, {"changed": 1, "filled": 1})

    def test_fill_unread_only_touches_unread_cells(self):
        from ocr_engine.ensemble import fill_unread
        base = {"players": [{"side": "BLUE", "playerName": "alice", "goals": 2, "saves": 0, "unread": {"saves": (1, 1)}}]}
        other = {"players": [{"side": "BLUE", "playerName": "AL1CE", "goals": 9, "saves": 3}]}
        n = fill_unread(base, [other])
        self.assertEqual((n, base["players"][0]["goals"], base["players"][0]["saves"]), (1, 2, 3))

    def test_registry_unknown_engine(self):
        with self.assertRaises(ValueError):
            registry.get_engine("nope")

    def test_registry_picks_registered_engine(self):
        registry.ENGINES["fake"] = "tests.test_engine_seam:FakeEngine"
        sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
        self.assertEqual(registry.get_engine("fake").name, "fake")
        del registry.ENGINES["fake"]


if __name__ == "__main__":
    unittest.main()
