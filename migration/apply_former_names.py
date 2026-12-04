"""Load former team names with placeholder rename dates (nobody tracked when they happened).

  python apply_former_names.py [--dry-run]

Reads `team_former_names` {former: current} from the hint file. For each pair the current team gets a name
history: former name until a date, current name from that date. The date is a pseudo-random day (fixed seed,
so it is reproducible) between the team's first and last match, because the real date is unknown. Teams
that already have a dated name history are left alone.
"""
import argparse
import json
import os
import random
from datetime import timedelta

import psycopg2

from migrate_sqlite_to_pg import DEFAULT_DSN, DEFAULT_SQLITE, _norm_team


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--hint", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "names_hint.json"))
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    former = json.load(open(args.hint)).get("team_former_names", {})
    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT set_config('app.actor', 'etl-former-names', true)")
    rng = random.Random(20261204)
    for old, current in former.items():
        cur.execute("SELECT team_id, id, name FROM team_names WHERE valid_from IS NULL AND valid_to IS NULL")
        row = next((r for r in cur.fetchall() if _norm_team(r[2]) == _norm_team(current)), None)
        if not row:
            print(f"skip {old!r}: no open name like {current!r}")
            continue
        team_id, name_id, name = row
        cur.execute("SELECT MIN(m.played_on), MAX(m.played_on) FROM matches m "
                    "WHERE m.blue_team_id = %s OR m.orange_team_id = %s", (team_id, team_id))
        first, last = cur.fetchone()
        if not first:
            print(f"skip {old!r}: team {name!r} has no matches")
            continue
        when = first + timedelta(days=rng.randint(0, max((last - first).days, 0)))
        cur.execute("UPDATE team_names SET valid_from = %s WHERE id = %s", (when, name_id))
        cur.execute("INSERT INTO team_names (team_id, name, valid_to) VALUES (%s,%s,%s)", (team_id, old, when))
        print(f"{old!r} -> {name!r}: renamed on {when} (placeholder date)")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
