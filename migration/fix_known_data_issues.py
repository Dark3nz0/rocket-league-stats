"""Hand corrections for source rows that are wrong in both legacy sources (DQ-3).

  python fix_known_data_issues.py [--dry-run]

On 2025-06-12 four early matches were saved with the player lists of two matches mixed together, so a player appears
twice with different sides and goals (the SQLite app and the SQL Server backup carry the same error). The loader keeps
the first row of each player; these corrections move the rows that landed on the wrong side, picked so that each team's
goals add up to its score and each match has one MVP:

  18:10  Marino  BLUE g6 MVP  ->  ORANGE g0     (the label "Rafa Marino Hugo Krane" lists him on orange)
  18:30  Hugo    BLUE g0      ->  ORANGE g1     (orange scored 2: Pepe 1 + Hugo 1)
  18:40  Krane   BLUE g0      ->  ORANGE g0     (label "Rafa Marino Hugo Krane")

Two matches had a generic "Bot" on each side, so only one bot row was kept. The first bot is now Samara and the
second Centice (both known bot names) and the lost rows are brought back (needs V4, a bot can be on both sides):

  2026-10-01  orange Bot -> Samara (g3 a1 s1 sh4 517 pts MVP)   blue Bot -> Centice (g1 sh1 166 pts)
  2026-10-08  blue Bot -> Samara (sh1 82 pts)                   orange Bot -> Centice (s1 sh1 164 pts)

Teams known only by roster (no name) are then re-identified from the corrected rosters. Idempotent: a row that is
already corrected is skipped.
"""
import argparse

import psycopg2

from migrate_sqlite_to_pg import DEFAULT_DSN

# (legacy_sqlite_id, player, wrong side, right side, goals, mvp)
FIXES = [
    (1749773400000, "Marino", "BLUE", "ORANGE", 0, False),
    (1749774600000, "Hugo",   "BLUE", "ORANGE", 1, False),
    (1749775200000, "Krane",  "BLUE", "ORANGE", 0, False),
]


# (legacy_sqlite_id, side, bot name, points, goals, assists, saves, shots, own_goals, mvp)
BOT_ROWS = [
    (1790917852920, "ORANGE", "Samara",  517, 3, 1, 1, 4, 0, True),
    (1790917852920, "BLUE",   "Centice", 166, 1, 0, 0, 1, 0, False),
    (1791522468175, "BLUE",   "Samara",   82, 0, 0, 0, 1, 0, False),
    (1791522468175, "ORANGE", "Centice", 164, 0, 0, 1, 1, 0, False),
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT set_config('app.actor', 'etl-known-fixes', true)")
    touched = set()
    for lid, player, wrong, right, goals, mvp in FIXES:
        cur.execute("""UPDATE match_player_stats s SET side = %s, goals = %s, mvp = %s
                       FROM matches m, players p
                       WHERE s.match_id = m.id AND p.id = s.player_id AND m.legacy_sqlite_id = %s
                         AND p.name = %s AND s.side = %s RETURNING m.id""", (right, goals, mvp, lid, player, wrong))
        row = cur.fetchone()
        print(f"{lid} {player}: {wrong} -> {right}" if row else f"{lid} {player}: already fixed or not found, skipped")
        if row:
            touched.add(row[0])
    for lid, side, bot, pts, g, a, sv, sh, og, mvp in BOT_ROWS:
        cur.execute("SELECT id FROM matches WHERE legacy_sqlite_id = %s", (lid,))
        m = cur.fetchone()
        cur.execute("SELECT id FROM players WHERE name = %s AND is_bot", (bot,))
        pl = cur.fetchone()
        if not m or not pl:
            print(f"{lid} {bot}: match or bot player missing, skipped")
            continue
        cur.execute("SELECT 1 FROM match_player_stats WHERE match_id = %s AND player_id = %s AND side = %s", (m[0], pl[0], side))
        if cur.fetchone():
            print(f"{lid} {bot} ({side}): already there, skipped")
            continue
        cur.execute("""UPDATE match_player_stats s SET player_id = %s FROM players p
                       WHERE s.match_id = %s AND s.side = %s AND p.id = s.player_id AND p.name = 'Bot'""", (pl[0], m[0], side))
        if cur.rowcount:
            print(f"{lid} {side}: Bot renamed to {bot}")
            continue
        cur.execute("""INSERT INTO match_player_stats (match_id, player_id, side, points, goals, assists, saves, shots,
                           own_goals, mvp) VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)""",
                    (m[0], pl[0], side, pts, g, a, sv, sh, og, mvp))
        print(f"{lid} {side}: {bot} row restored")
    for mid in sorted(touched):
        cur.execute("""SELECT side, SUM(goals) FROM match_player_stats WHERE match_id = %s GROUP BY side""", (mid,))
        got = dict(cur.fetchall())
        cur.execute("SELECT blue_score, orange_score FROM matches WHERE id = %s", (mid,))
        b, o = cur.fetchone()
        print(f"match {mid}: goals blue {got.get('BLUE')}/{b}, orange {got.get('ORANGE')}/{o}")
        for side, col in (("BLUE", "blue_team_id"), ("ORANGE", "orange_team_id")):
            cur.execute("""SELECT array_agg(s.player_id ORDER BY s.player_id) FROM match_player_stats s
                           JOIN players p ON p.id = s.player_id WHERE s.match_id = %s AND s.side = %s AND NOT p.is_bot""",
                        (mid, side))
            roster = cur.fetchone()[0]
            cur.execute(f"SELECT {col} FROM matches WHERE id = %s", (mid,))
            current = cur.fetchone()[0]
            # a team that already played with exactly this roster in another match, or keep the current one
            cur.execute("""SELECT r.team_id FROM (
                              SELECT v.team_id, v.match_id, array_agg(v.player_id ORDER BY v.player_id) a
                              FROM v_team_match_roster v WHERE v.match_id <> %s GROUP BY v.team_id, v.match_id) r
                           WHERE r.a = %s::bigint[] ORDER BY r.team_id LIMIT 1""", (mid, roster))
            hit = cur.fetchone()
            if hit and hit[0] != current:
                cur.execute(f"UPDATE matches SET {col} = %s WHERE id = %s", (hit[0], mid))
                print(f"match {mid} {side}: team {current} -> {hit[0]} (same roster elsewhere)")
                cur.execute("""SELECT NOT EXISTS (SELECT 1 FROM matches WHERE blue_team_id = %(t)s OR orange_team_id = %(t)s)
                                  AND NOT EXISTS (SELECT 1 FROM team_names WHERE team_id = %(t)s)
                                  AND NOT EXISTS (SELECT 1 FROM championships WHERE team_id = %(t)s)""", {"t": current})
                if cur.fetchone()[0]:
                    cur.execute("DELETE FROM teams WHERE id = %s", (current,))
                    print(f"removed empty unnamed team {current}")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
