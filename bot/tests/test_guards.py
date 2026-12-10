"""Structural guards: cheap checks that keep whole classes of bot bugs from coming back."""
import ast
import os
import re
import string
import unittest

from rlbot import i18n
from rlbot.commands import READ, WRITE, Bot

PKG = os.path.join(os.path.dirname(__file__), "..", "rlbot")


def modules():
    for fn in sorted(os.listdir(PKG)):
        if fn.endswith(".py"):
            yield fn, ast.parse(open(os.path.join(PKG, fn)).read())


def is_t_call(n):
    return isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and n.func.id == "t"


def bound_names(fn):
    """Names bound inside one function (own scope only, nested functions excluded)."""
    out = set(a.arg for a in fn.args.args + fn.args.kwonlyargs + fn.args.posonlyargs)
    stack = list(ast.iter_child_nodes(fn))
    while stack:
        n = stack.pop()
        if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)):
            continue
        if isinstance(n, ast.Name) and isinstance(n.ctx, (ast.Store, ast.Del)):
            out.add(n.id)
        if isinstance(n, ast.ExceptHandler) and n.name:
            out.add(n.name)
        stack.extend(ast.iter_child_nodes(n))
    return out


class Guards(unittest.TestCase):
    def test_no_local_named_t_in_a_function_that_calls_t(self):
        for fn_name, tree in modules():
            for f in ast.walk(tree):
                if isinstance(f, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    calls = any(is_t_call(n) for n in ast.walk(f))
                    if calls:
                        self.assertNotIn("t", bound_names(f), f"{fn_name}:{f.name} shadows t()")

    def literal_keys(self, node):
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            return [node.value]
        if isinstance(node, ast.IfExp):
            return self.literal_keys(node.body) + self.literal_keys(node.orelse)
        return []

    def t_calls(self):
        for fn_name, tree in modules():
            for n in ast.walk(tree):
                if is_t_call(n) and n.args:
                    yield fn_name, n

    def test_every_literal_key_exists_in_both_catalogs(self):
        for fn_name, n in self.t_calls():
            for k in self.literal_keys(n.args[0]):
                for lang, cat in i18n.CATALOGS.items():
                    self.assertIn(k, cat, f"{fn_name}:{n.lineno} t({k!r}) missing in {lang}")

    def test_dynamic_keys_exist(self):
        for lang, cat in i18n.CATALOGS.items():
            for k in ("result_WIN", "result_LOSS", "result_DRAW", "todo_name", "todo_logo", "todo_scene"):
                self.assertIn(k, cat, lang)

    def test_t_keyword_arguments_match_the_placeholders(self):
        for fn_name, n in self.t_calls():
            keys = self.literal_keys(n.args[0]) if n.args else []
            if any(k.arg is None for k in n.keywords):
                continue
            given = {k.arg for k in n.keywords}
            for k in keys:
                for lang, cat in i18n.CATALOGS.items():
                    need = {f for _, f, _, _ in string.Formatter().parse(cat[k]) if f}
                    if need or given:
                        self.assertEqual(need, given, f"{fn_name}:{n.lineno} t({k!r}) in {lang}")

    def test_every_command_has_a_handler_and_a_help_row(self):
        listed = {r[0].split()[0][1:] for _, rows in i18n.HELP_ES for r in rows}
        for c in WRITE | READ:
            self.assertTrue(callable(getattr(Bot, "c_" + c, None)), c)
            self.assertIn(c, listed, c)
        handlers = {n[2:] for n in dir(Bot) if n.startswith("c_")}
        self.assertEqual(WRITE | READ, handlers)

    def test_aliases_target_real_commands(self):
        for lang, table in i18n.ALIASES.items():
            for alias, real in table.items():
                self.assertIn(real, WRITE | READ, f"{lang}:{alias}")
                self.assertNotIn(alias, WRITE | READ, f"alias {alias} hides a real command")

    def test_help_messages_fit_discord(self):
        for lang in i18n.CATALOGS:
            i18n.set_lang(lang)
            try:
                self.assertTrue(all(0 < len(m) < 2000 for m in i18n.help_messages()), lang)
            finally:
                i18n.set_lang("es")

    def test_main_never_cuts_a_reply_by_slicing(self):
        src = open(os.path.join(PKG, "main.py")).read()
        self.assertFalse(re.search(r"r\[:\d+\]", src))


if __name__ == "__main__":
    unittest.main()
