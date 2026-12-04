"""Create teams (name + declared members) that exist outside the match data, e.g. from a roster sheet.

  python create_declared_teams.py [--dry-run]

Reads `declared_teams` {team name: [player names]} from the hint file. A team whose name already exists only gets
its members declared; unknown players are reported and skipped (humans only). Idempotent.
"""
import argparse
import json
import os

import psycopg2

from migrate_sqlite_to_pg import DEFAULT_DSN, DEFAULT_SQLITE, _norm_team


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--hint", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "names_hint.json"))
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    declared = json.load(open(args.hint)).get("declared_teams", {})
    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT set_config('app.actor', 'etl-declared-teams', true)")
    cur.execute("SELECT lower(name), id FROM players WHERE NOT is_bot")
    players = dict(cur.fetchall())
    cur.execute("SELECT team_id, name FROM team_names")
    teams = {_norm_team(n): t for t, n in cur.fetchall()}
    for name, members in declared.items():
        tid = teams.get(_norm_team(name))
        if tid is None:
            cur.execute("INSERT INTO teams DEFAULT VALUES RETURNING id")
            tid = cur.fetchone()[0]
            cur.execute("INSERT INTO team_names (team_id, name) VALUES (%s,%s)", (tid, name))
            teams[_norm_team(name)] = tid
            print(f"created team {name!r}")
        for m in members:
            pid = players.get(m.lower())
            if pid is None:
                print(f"  unknown player {m!r} for {name!r}")
                continue
            cur.execute("INSERT INTO team_members (team_id, player_id, source) VALUES (%s,%s,'SHEET') ON CONFLICT DO NOTHING",
                        (tid, pid))
        print(f"  {name!r}: members {members}")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
