"""Legacy SQLite -> PostgreSQL (V1 normalized schema) ETL.

Usage:
    python profile_sqlite.py                       # 1. inspect real data shapes first (default: ../legacy/data/rocket_ia.db)
    python migrate_sqlite_to_pg.py --dry-run       # 2. full run, rolled back at the end
    python migrate_sqlite_to_pg.py                 # 3. real run

Properties:
  * single transaction: all or nothing
  * idempotent: matches/championships/pending uploads keyed by legacy_sqlite_id
  * never guesses silently: anything unresolvable is written to out/etl_issues.csv;
    with --strict the first issue aborts the run
  * ends with a reconciliation report against the legacy historical_* tables;
    exit code 2 when something does not reconcile
"""
import argparse
import csv
import json
import os
import re
import sqlite3
import sys
from collections import Counter
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

import psycopg2

DEFAULT_DSN = "dbname={db} user={user} password={pw} host={host} port={port}".format(
    db=os.getenv("POSTGRES_DB", "rocket_league"),
    user=os.getenv("POSTGRES_USER", "rl_admin"),
    pw=os.getenv("POSTGRES_PASSWORD", "changeme_local"),
    host=os.getenv("POSTGRES_HOST", "localhost"),
    port=os.getenv("POSTGRES_PORT", "5432"),
)


LOCAL_TZ = ZoneInfo("America/Mexico_City")
SESSION_SHIFT_HOURS = 6   # sessions start Thursday ~22:30 and end ~01:30 Friday
DEFAULT_SQLITE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "legacy", "data", "rocket_ia.db")


class Issues:
    def __init__(self, strict):
        self.rows, self.strict = [], strict

    def add(self, table, legacy_id, kind, detail):
        self.rows.append((table, legacy_id, kind, detail))
        if self.strict:
            raise SystemExit(f"STRICT: {table}#{legacy_id} {kind}: {detail}")

    def write(self, path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["table", "legacy_id", "kind", "detail"])
            w.writerows(self.rows)


# ---------- normalization helpers ----------
def clean_name(s):
    return re.sub(r"\s+", " ", s).strip() if s else ""


LINEUP_TOKENS = {"vic", "pp", "os", "rafa", "sofi", "fabri", "rodri"}   # short names used in lineup labels
TEAM_FIX = {}   # lowercase variant spelling -> canonical team name (from the optional hint file)


def is_lineup_label(name):
    toks = name.lower().split()
    return len(toks) >= 2 and all(t in LINEUP_TOKENS for t in toks)


def load_hint(path):
    """Optional alias/bot hint file. Only cleans names during import; the DB stays the source of truth."""
    alias, bots, bot_fix = {}, {}, {}
    TEAM_FIX.clear()
    if path and os.path.exists(path):
        h = json.load(open(path))
        for canon, al in h.get("humans", {}).items():
            alias.update({a.lower(): canon for a in al})
            LINEUP_TOKENS.update(a.lower() for a in al)
            LINEUP_TOKENS.add(canon.lower())
        for canon, al in h.get("bots", {}).items():
            bots.update({a.lower(): canon for a in al})
        bot_fix = {k.lower(): v for k, v in h.get("bot_name_fixes", {}).items()}
        TEAM_FIX.update({k.lower(): v for k, v in h.get("team_name_fixes", {}).items()})
    return alias, bots, bot_fix


def resolve_name(name, flagged_bot, hint):
    """-> (canonical name, is_bot). Bot flag from the data wins; hint only fixes spelling."""
    alias, bots, bot_fix = hint
    key = name.lower()
    if flagged_bot:
        return bot_fix.get(key) or bots.get(key, name), True
    if key in bots and key not in alias:
        return bots[key], True
    return alias.get(key, name), False


def parse_date(raw):
    """Returns (date, datetime|None). Accepts ISO date / datetime only; anything else is an issue."""
    if raw is None:
        return None, None
    s = str(raw).strip()
    m = re.fullmatch(r"(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}(?::\d{2})?).*)?", s)
    if not m:
        return None, None
    d = date.fromisoformat(m.group(1))
    dt = None
    if m.group(2):
        try:
            dt = datetime.fromisoformat(s.replace("Z", "+00:00"))
            if dt.tzinfo is not None:   # session day: Thursday night runs past midnight, so shift back 6 hours
                d = (dt.astimezone(LOCAL_TZ) - timedelta(hours=SESSION_SHIFT_HOURS)).date()
        except ValueError:
            dt = None
    return d, dt


def to_int(v):
    if v is None or v == "":
        return 0
    return int(float(v))


def to_bool(v):
    if isinstance(v, str):
        return v.strip().lower() in ("1", "true", "yes", "y", "t")
    return bool(v)


def norm_side(v, blue_team, orange_team):
    if v is None:
        return None
    s = str(v).strip().upper()
    if s in ("BLUE", "B", "AZUL"):
        return "BLUE"
    if s in ("ORANGE", "O", "NARANJA"):
        return "ORANGE"
    if blue_team and s == blue_team.strip().upper():
        return "BLUE"
    if orange_team and s == orange_team.strip().upper():
        return "ORANGE"
    return None


def parse_player_entries(raw, default_side=None):
    """Legacy JSON blob -> list of dicts. Supported shapes:
       [ {name,...}, ... ] | {name: {...}} | {name,...} | {"blue":[...], "orange":[...]}
    """
    if not raw:
        return []
    parsed = json.loads(raw)
    out = []
    if isinstance(parsed, list):
        out = [e for e in parsed if isinstance(e, dict)]
    elif isinstance(parsed, dict):
        lowered = {k.lower(): v for k, v in parsed.items()}
        if "name" in lowered or "player" in lowered:
            out = [parsed]
        elif set(lowered) & {"blue", "orange"} and all(isinstance(v, list) for v in lowered.values()):
            for side_key, lst in lowered.items():
                out += [{**e, "side": side_key} for e in lst if isinstance(e, dict)]
        else:
            out = [{"name": k, **v} for k, v in parsed.items() if isinstance(v, dict)]
    if default_side:
        out = [{"side": default_side, **e} for e in out]
    return out


# ---------- lookup caches ----------
class Lookups:
    def __init__(self, cur):
        self.cur = cur
        self.players, self.teams, self.modes = {}, {}, {}
        cur.execute("SELECT team_id, name FROM team_names")
        for i, n in cur.fetchall():
            self.teams[n.lower()] = i
        for table, cache, col in (("players", self.players, "name"), ("game_modes", self.modes, "code")):
            cur.execute(f"SELECT id, {col} FROM {table}")
            for i, n in cur.fetchall():
                cache[n.lower()] = i
        self.new_players, self.name_variants = [], {}
        self.assets = {}
        self.rosters = {}
        self.bot_ids = set()
        cur.execute("SELECT lower(name) FROM known_bot_names")
        self.known_bots = {r[0] for r in cur.fetchall()}
        cur.execute("SELECT id FROM players WHERE is_bot")
        self.bot_ids.update(r[0] for r in cur.fetchall())

    def asset(self, raw, issues=None, table="", legacy_id=None):
        """Legacy image reference -> assets row. http(s) = URL provider; anything else = LOCAL (needs review)."""
        value = (raw or "").strip()
        if not value:
            return None
        provider = "URL" if re.match(r"https?://", value, re.I) else "LOCAL"
        key = (provider, value)
        if key not in self.assets:
            self.cur.execute(
                """INSERT INTO assets (provider_code, storage_key) VALUES (%s, %s)
                   ON CONFLICT (provider_code, storage_key) DO UPDATE SET storage_key = EXCLUDED.storage_key
                   RETURNING id""", key)
            self.assets[key] = self.cur.fetchone()[0]
            if provider == "LOCAL" and issues is not None:
                issues.add(table, legacy_id, "LEGACY_IMAGE_NOT_URL",
                           f"{value!r} stored as LOCAL asset; copy the file into the local asset dir or fix the link")
        return self.assets[key]

    def _get(self, cache, table, col, value, extra_ret=False):
        key = value.lower()
        if key not in cache:
            self.cur.execute(f"INSERT INTO {table} ({col}) VALUES (%s) RETURNING id", (value,))
            cache[key] = self.cur.fetchone()[0]
        return cache[key]

    def player(self, raw, bot=False):
        name = clean_name(raw)
        key = name.lower()
        if key in self.players:
            first = self.name_variants.setdefault(key, name)
            if first != name:
                self.name_variants[key + "|" + name] = name  # record spelling variant
            return self.players[key]
        self.name_variants[key] = name
        self.new_players.append(name)
        bot = bot or key in self.known_bots
        self.cur.execute("INSERT INTO players (name, is_bot) VALUES (%s, %s) RETURNING id", (name, bot))
        self.players[key] = self.cur.fetchone()[0]
        if bot:
            self.bot_ids.add(self.players[key])
        return self.players[key]

    def team(self, raw):
        """Legacy data only has names, so each distinct name becomes one team with one unbounded name
        period. Renames cannot be detected here: merge/rename afterwards via the API (task A-14)."""
        name = clean_name(raw)
        if not name or name.lower().startswith("noname"):   # legacy placeholder = unnamed team
            return None
        if is_lineup_label(name):   # "Rafa Marino Hugo": a lineup typed as a name = unnamed team
            return None
        name = TEAM_FIX.get(name.lower(), name)
        key = name.lower()
        if key not in self.teams:
            self.cur.execute("INSERT INTO teams DEFAULT VALUES RETURNING id")
            tid = self.cur.fetchone()[0]
            self.cur.execute("INSERT INTO team_names (team_id, name) VALUES (%s, %s)", (tid, name))
            self.teams[key] = tid
        return self.teams[key]

    def roster_team(self, player_ids):
        """Team identified only by who played: reuse a team that already fielded exactly this roster, else create
        an unnamed team (no team_names row). Naming it later is a normal rename."""
        ids = sorted(set(player_ids))
        key = tuple(ids)
        if key not in self.rosters:
            self.cur.execute(
                """SELECT team_id FROM (
                       SELECT team_id, match_id, array_agg(player_id ORDER BY player_id) AS a
                       FROM v_team_match_roster GROUP BY team_id, match_id) x
                   WHERE a = %s::bigint[] ORDER BY team_id LIMIT 1""", (ids,))
            row = self.cur.fetchone()
            if row:
                self.rosters[key] = row[0]
            else:
                self.cur.execute("INSERT INTO teams DEFAULT VALUES RETURNING id")
                self.rosters[key] = self.cur.fetchone()[0]
        return self.rosters[key]

    def mode(self, raw):
        code = clean_name(raw).upper() or "UNKNOWN"
        return self._get(self.modes, "game_modes", "code", code)


def _norm_team(s):
    import unicodedata
    s = unicodedata.normalize("NFD", s.lower())
    s = re.sub(r"[^a-z0-9]", "", "".join(c for c in s if unicodedata.category(c) != "Mn"))
    for p in ("los", "las", "el"):
        if s.startswith(p) and len(s) > len(p) + 3:
            s = s[len(p):]
    return s.rstrip("s")


def apply_champion_sheet(cur, lk, path, issues, stats):
    """Reconcile `championships` with a hand-kept list {"team": ["dd/mm/yyyy", ...]} (the sheet wins).
    A listed title with no row within 3 days is created from that day's final (winner side), which also
    names the winning team when it has no name. Rows the sheet does not list are kept and reported."""
    sheet = json.load(open(path))
    wanted = sorted((datetime.strptime(d, "%d/%m/%Y").date(), TEAM_FIX.get(t.lower(), t))
                    for t, ds in sheet.items() if not t.startswith("_") for d in ds)
    cur.execute("""SELECT c.id, c.won_on, c.team_id,
                          (SELECT string_agg(name, '|') FROM team_names tn WHERE tn.team_id = c.team_id)
                   FROM championships c ORDER BY c.won_on""")
    rows = [list(r) for r in cur.fetchall()]
    used = set()
    for won_on, team in wanted:
        key = _norm_team(team)
        hit = next((r for r in rows if r[0] not in used and abs((r[1] - won_on).days) <= 3
                    and any(_norm_team(n) == key for n in (r[3] or "").split("|"))), None)
        if hit:
            used.add(hit[0])
            if hit[1] != won_on:
                cur.execute("UPDATE championships SET won_on = %s WHERE id = %s", (won_on, hit[0]))
                stats["championships_date_fixed_from_sheet"] += 1
            continue
        cur.execute("""SELECT m.id, r.winning_side, m.blue_team_id, m.orange_team_id FROM matches m
                       JOIN v_match_results r ON r.id = m.id
                       WHERE m.is_final AND m.played_on = %s ORDER BY m.id DESC LIMIT 1""", (won_on,))
        fm = cur.fetchone()
        match_id, team_id = None, None
        if fm and fm[1] in ("BLUE", "ORANGE"):
            match_id, team_id = fm[0], fm[2] if fm[1] == "BLUE" else fm[3]
            cur.execute("SELECT 1 FROM team_names WHERE team_id = %s", (team_id,))
            if not cur.fetchone():
                cur.execute("INSERT INTO team_names (team_id, name) VALUES (%s, %s)", (team_id, team))
                lk.teams[team.lower()] = team_id
                stats["teams_named_from_sheet"] += 1
        if team_id is None:
            team_id = lk.team(team)
        cur.execute("INSERT INTO championships (won_on, team_id, match_id) VALUES (%s,%s,%s) RETURNING id",
                    (won_on, team_id, match_id))
        cid = cur.fetchone()[0]
        if match_id:
            cur.execute("""INSERT INTO championship_roster (championship_id, player_id)
                           SELECT %s, mps.player_id FROM match_player_stats mps JOIN players p ON p.id = mps.player_id
                           WHERE mps.match_id = %s AND NOT p.is_bot
                             AND mps.side = (SELECT winning_side FROM v_match_results WHERE id = %s)
                           ON CONFLICT DO NOTHING""", (cid, match_id, match_id))
        else:
            issues.add("championships", cid, "SHEET_CHAMPION_NO_FINAL", f"{won_on} {team}: no final match that day, no roster")
        stats["championships_added_from_sheet"] += 1
    for r in rows:
        if r[0] not in used:
            issues.add("championships", r[0], "CHAMPION_NOT_IN_SHEET", f"{r[1]} {r[3]}: kept, the sheet does not list it")


# ---------- migration ----------
def migrate(sq, cur, args, issues):
    cur.execute("SELECT set_config('app.actor', 'etl-migration', true)")  # audit_log attribution
    lk = Lookups(cur)
    hint = load_hint(args.names_file)
    stats = Counter()

    for row in sq.execute("SELECT * FROM matches ORDER BY id"):
        mid = row["id"]
        played_on, played_at = parse_date(row["date"])
        if played_on is None:
            issues.add("matches", mid, "BAD_DATE", repr(row["date"]))
            stats["matches_skipped"] += 1
            continue
        if row["blueScore"] is None or row["orangeScore"] is None:
            issues.add("matches", mid, "NULL_SCORE", f"{row['blueScore']}-{row['orangeScore']}")
        b_score, o_score = to_int(row["blueScore"]), to_int(row["orangeScore"])
        if b_score < 0 or o_score < 0:
            issues.add("matches", mid, "NEGATIVE_SCORE", f"{b_score}-{o_score}")
            stats["matches_skipped"] += 1
            continue

        is_final = bool(row["isChampionship"])  # legacy flag is read as "la final final" (open question Q15)
        if is_final and b_score == o_score:
            issues.add("matches", mid, "FINAL_IS_DRAW", "legacy final with equal scores; imported as a normal match")
            is_final = False
        cur.execute(
            """INSERT INTO matches (legacy_sqlite_id, played_on, played_at, game_mode_id,
                   blue_team_id, orange_team_id, blue_score, orange_score, is_final,
                   notes, image_asset_id, ingestion_source)
               VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,'LEGACY_SQLITE')
               ON CONFLICT (legacy_sqlite_id) DO NOTHING RETURNING id""",
            (mid, played_on, played_at, lk.mode(row["mode"]), lk.team(row["teamBlueName"]),
             lk.team(row["teamOrangeName"]), b_score, o_score, is_final,
             row["notes"], lk.asset(row["imageUrl"], issues, "matches", mid)),
        )
        res = cur.fetchone()
        if not res:
            stats["matches_already_present"] += 1
            continue
        new_id = res[0]
        stats["matches_inserted"] += 1

        # --- players: `players` blob is authoritative; `myStats` only fills gaps
        try:
            entries = [(e, "players") for e in parse_player_entries(row["players"])]
            my = parse_player_entries(row["myStats"])
        except (ValueError, TypeError) as ex:
            issues.add("matches", mid, "BAD_JSON", str(ex))
            continue
        for e in my:
            if not (e.get("name") or e.get("player")):
                if args.me:
                    e = {**e, "name": args.me}
                else:
                    issues.add("matches", mid, "MYSTATS_NO_NAME", "pass --me NAME to attribute")
                    continue
            entries.append((e, "myStats"))

        seen = {}
        for e, src in entries:
            raw_name = e.get("name") or e.get("player")
            name = clean_name(raw_name)
            if not name:
                issues.add("matches", mid, "NO_PLAYER_NAME", f"{src}: {e}")
                continue
            side = norm_side(e.get("side") or e.get("team") or e.get("color"),
                             row["teamBlueName"], row["teamOrangeName"])
            vals = {
                "points": to_int(e.get("points", e.get("score"))),
                "goals": to_int(e.get("goals")), "assists": to_int(e.get("assists")),
                "saves": to_int(e.get("saves")), "shots": to_int(e.get("shots")),
                "own_goals": to_int(e.get("own_goals", e.get("ownGoals"))),
            }
            if any(v < 0 for v in vals.values()):
                issues.add("matches", mid, "NEGATIVE_STAT", f"{name}: {vals}")
                continue
            bot_flag = to_bool(e.get("isBot", e.get("bot", False))) or bool(args.bot_re and re.search(args.bot_re, name, re.I))
            key = f"{name.lower()}|{side}" if bot_flag else name.lower()   # a bot can be on both sides
            if key in seen:
                prev = seen[key]
                if any(prev["vals"][k] != vals[k] for k in vals):
                    issues.add("matches", mid, "DUPLICATE_PLAYER_CONFLICT",
                               f"{name}: {prev['src']} vs {src} differ; kept {prev['src']}")
                continue
            if side is None:
                issues.add("matches", mid, "NO_SIDE", f"{name} ({src}); player skipped")
                continue
            if "rosca" in e:  # rosca is derived now (team finished with 0 goals); report disagreements
                own, opp = (b_score, o_score) if side == "BLUE" else (o_score, b_score)
                derived = own == 0 and opp > 0
                if to_bool(e["rosca"]) != derived:
                    issues.add("matches", mid, "ROSCA_DEFINITION_DIFF",
                               f"{name}: legacy rosca={e['rosca']} but team score {own}-{opp}")
            is_bot = to_bool(e.get("isBot", e.get("bot", False))) or bool(args.bot_re and re.search(args.bot_re, name, re.I))
            name, is_bot = resolve_name(name, is_bot, hint)
            key = f"{name.lower()}|{side}" if is_bot else name.lower()
            if key in seen:
                continue
            seen[key] = {"name": name, "side": side, "vals": vals, "src": src, "bot": is_bot,
                         "mvp": to_bool(e.get("isMVP", e.get("mvp", False)))}

        side_ids = {"BLUE": [], "ORANGE": []}
        for p in seen.values():
            pid = lk.player(p["name"], p["bot"])
            if pid not in lk.bot_ids:          # bots are individuals, never part of a team roster
                side_ids[p["side"]].append(pid)
            cur.execute(
                """INSERT INTO match_player_stats (match_id, player_id, side, points, goals, assists,
                       saves, shots, own_goals, mvp)
                   VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
                (new_id, pid, p["side"], p["vals"]["points"], p["vals"]["goals"],
                 p["vals"]["assists"], p["vals"]["saves"], p["vals"]["shots"], p["vals"]["own_goals"],
                 p["mvp"]),
            )
            stats["player_stats_inserted"] += 1
        # unnamed teams: identify the side by its roster so it still accumulates stats
        for side, col in (("BLUE", "blue_team_id"), ("ORANGE", "orange_team_id")):
            if side_ids[side]:
                cur.execute(f"SELECT {col} FROM matches WHERE id = %s", (new_id,))
                if cur.fetchone()[0] is None:
                    cur.execute(f"UPDATE matches SET {col} = %s WHERE id = %s",
                                (lk.roster_team(side_ids[side]), new_id))
                    stats["unnamed_team_sides_resolved_by_roster"] += 1
        if not seen:
            issues.add("matches", mid, "NO_PLAYER_STATS", "match migrated without player rows")
        if sum(1 for p in seen.values() if p["mvp"]) > 1:
            issues.add("matches", mid, "MULTIPLE_MVP", "")

    # --- championships
    for row in sq.execute("SELECT * FROM championships ORDER BY id"):
        d, _ = parse_date(row["date"])
        if d is None or not clean_name(row["team_name"]):
            issues.add("championships", row["id"], "BAD_ROW", f"{row['date']!r} / {row['team_name']!r}")
            continue
        team_id = lk.team(row["team_name"])
        cur.execute(
            """SELECT id FROM matches WHERE is_final AND played_on = %s
                  AND (blue_team_id = %s OR orange_team_id = %s) ORDER BY id""", (d, team_id, team_id))
        cands = [r[0] for r in cur.fetchall()]
        match_id = cands[-1] if len(cands) == 1 else None
        if len(cands) > 1:
            issues.add("championships", row["id"], "AMBIGUOUS_MATCH", f"candidates {cands}; match_id left NULL")
        cur.execute(
            """INSERT INTO championships (legacy_sqlite_id, won_on, team_id, match_id)
               VALUES (%s,%s,%s,%s) ON CONFLICT (legacy_sqlite_id) DO NOTHING RETURNING id""",
            (row["id"], d, team_id, match_id))
        res = cur.fetchone()
        if not res:
            stats["championships_already_present"] += 1
            continue
        stats["championships_inserted"] += 1
        for col in ("j1", "j2", "j3", "j4"):
            if clean_name(row[col]):
                cur.execute("INSERT INTO championship_roster VALUES (%s,%s) ON CONFLICT DO NOTHING",
                            (res[0], lk.player(*resolve_name(clean_name(row[col]), False, hint))))

    if args.champions_file and os.path.exists(args.champions_file):
        apply_champion_sheet(cur, lk, args.champions_file, issues, stats)

    cur.execute("SELECT played_on, COUNT(*) FROM matches WHERE is_final GROUP BY played_on HAVING COUNT(*) > 1")
    for d, n in cur.fetchall():
        issues.add("matches", None, "MULTIPLE_FINALS_SAME_DAY", f"{d}: {n} matches flagged as final")

    cur.execute("""SELECT m.id, m.played_on FROM matches m WHERE m.is_final AND m.legacy_sqlite_id IS NOT NULL
                   AND NOT EXISTS (SELECT 1 FROM championships c WHERE c.match_id = m.id OR c.won_on = m.played_on)""")
    for mid_, d in cur.fetchall():
        issues.add("matches", mid_, "FINAL_WITHOUT_CHAMPIONSHIP", f"{d}: final has no legacy championships row; add one or run the crowning step")

    # --- pending screenshots
    for row in sq.execute("SELECT * FROM pending_matches ORDER BY id"):
        d, _ = parse_date(row["date"])
        if d is None:
            issues.add("pending_matches", row["id"], "BAD_DATE", repr(row["date"]))
            continue
        cur.execute(
            """INSERT INTO pending_match_uploads (legacy_sqlite_id, match_date, image_asset_id, notes)
               VALUES (%s,%s,%s,%s) ON CONFLICT (legacy_sqlite_id) DO NOTHING""",
            (row["id"], d, lk.asset(row["imageUrl"], issues, "pending_matches", row["id"]), row["notes"]))
        stats["pending_inserted"] += cur.rowcount

    print("--- LOAD SUMMARY ---")
    for k, v in sorted(stats.items()):
        print(f"{k}: {v}")
    print(f"new players: {len(lk.new_players)} -> {', '.join(lk.new_players)}")
    variants = [v for k, v in lk.name_variants.items() if "|" in k]
    if variants:
        print(f"WARNING player spelling variants merged (case-insensitive): {variants}")
    return stats


def reconcile(sq, cur):
    """Compare derived v_player_totals with legacy historical_players_* tables."""
    bad = 0
    print("\n--- RECONCILIATION ---")
    cur.execute("SELECT COUNT(*) FROM matches WHERE legacy_sqlite_id IS NOT NULL")
    n_pg = cur.fetchone()[0]
    n_sq = sq.execute("SELECT COUNT(*) FROM matches").fetchone()[0]
    print(f"matches: legacy={n_sq} new={n_pg} {'OK' if n_sq == n_pg else 'MISMATCH'}")
    bad += n_sq != n_pg

    checks = [("historical_players_alltime", None),
              ("historical_players_2026", 2026)]
    fields = ["matches_played", "wins", "losses", "goals", "mvp", "roscas"]
    for table, year in checks:
        cols = [r[1] for r in sq.execute(f"PRAGMA table_info({table})")]
        if not cols:
            continue
        use = [f for f in fields if f in cols]
        print(f"\n[{table}]")
        before = bad
        for legacy in sq.execute(f"SELECT name, {', '.join(use)} FROM {table}"):
            where = "AND EXTRACT(YEAR FROM played_on) = %s" if year else ""
            cur.execute(
                f"""SELECT COUNT(*),
                           COUNT(*) FILTER (WHERE result='WIN'), COUNT(*) FILTER (WHERE result='LOSS'),
                           COALESCE(SUM(goals),0), COUNT(*) FILTER (WHERE mvp), COUNT(*) FILTER (WHERE rosca)
                    FROM v_player_match_results v JOIN players p ON p.id = v.player_id
                    WHERE lower(p.name) = lower(%s) {where}""",
                (clean_name(legacy["name"]),) + ((year,) if year else ()))
            new = dict(zip(fields, cur.fetchone()))
            diffs = [f"{f}: old={legacy[f]} new={new[f]}" for f in use if (legacy[f] or 0) != new[f]]
            if diffs:
                bad += 1
                print(f"  MISMATCH {legacy['name']}: " + "; ".join(diffs))
        if bad == before:
            print("  all players match")
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sqlite", default=DEFAULT_SQLITE, help="legacy SQLite file (default: legacy/data/rocket_ia.db)")
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--dry-run", action="store_true", help="run everything, then roll back")
    ap.add_argument("--strict", action="store_true", help="abort on first data issue")
    ap.add_argument("--me", help="player name to attribute nameless myStats blobs to")
    ap.add_argument("--bot-re", help="regex: player names matching it are imported as bots (individual stats, no team)")
    ap.add_argument("--bot-names-file", help="text file, one bot name per line; added to known_bot_names before the load")
    ap.add_argument("--names-file", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "names_hint.json"),
                    help="optional alias/bot hint JSON (not a source of truth)")
    ap.add_argument("--champions-file", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "champions_sheet.json"),
                    help="optional {team: [dd/mm/yyyy]} list of titles; the sheet wins over legacy rows")
    ap.add_argument("--out", default="out")
    args = ap.parse_args()

    sq = sqlite3.connect(f"file:{args.sqlite}?mode=ro", uri=True)
    sq.row_factory = sqlite3.Row
    issues = Issues(args.strict)
    pg = psycopg2.connect(args.dsn)
    try:
        with pg.cursor() as cur:
            if args.bot_names_file:
                with open(args.bot_names_file) as f:
                    for line in f:
                        if clean_name(line):
                            cur.execute("INSERT INTO known_bot_names (name) VALUES (%s) ON CONFLICT DO NOTHING", (clean_name(line),))
            migrate(sq, cur, args, issues)
            bad = reconcile(sq, cur)
        issues.write(os.path.join(args.out, "etl_issues.csv"))
        print(f"\nissues: {len(issues.rows)} (see {args.out}/etl_issues.csv)  "
              f"{dict(Counter(r[2] for r in issues.rows))}")
        if args.dry_run:
            pg.rollback()
            print("DRY RUN: rolled back")
        else:
            pg.commit()
            print("COMMITTED")
        sys.exit(2 if bad else 0)
    except BaseException:
        pg.rollback()
        raise
    finally:
        sq.close()
        pg.close()


if __name__ == "__main__":
    main()
