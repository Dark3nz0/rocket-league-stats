"""Load former team names with placeholder rename dates (nobody tracked when they happened).

  python apply_former_names.py [--dry-run]

Reads `team_former_names` {former: current} from the hint file. For each pair the team gets a name history:
former name until a date, current name from that date. Cases:
  * the current name exists                      -> the former name is added with an end date
  * only the former name exists (renamed since)  -> the current name is added from the date
  * both exist as separate teams                 -> the former team is merged into the current one; its
    matches and titles move over, and the date is the day after its last match
The date is a pseudo-random day (fixed seed, reproducible) since the real date is unknown: between the team's
first and last match when the former name is added, after its last match when the new name is added.
"""
import argparse
import json
import os
import random
from datetime import date, timedelta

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

    def find(name):
        cur.execute("SELECT team_id, id, name FROM team_names WHERE valid_from IS NULL AND valid_to IS NULL")
        return next((r for r in cur.fetchall() if _norm_team(r[2]) == _norm_team(name)), None)

    def span(team_id):
        cur.execute("SELECT MIN(d), MAX(d) FROM (SELECT played_on d FROM matches WHERE blue_team_id = %s OR orange_team_id = %s "
                    "UNION ALL SELECT won_on FROM championships WHERE team_id = %s) x", (team_id,) * 3)
        return cur.fetchone()

    for old, current in former.items():
        cur_row, old_row = find(current), find(old)
        if cur_row and old_row and cur_row[0] == old_row[0]:
            print(f"skip {old!r}: already the same team")
            continue
        if not cur_row and not old_row:
            print(f"skip {old!r}: neither {old!r} nor {current!r} exists")
            continue
        if cur_row and old_row:                       # merge the former team into the current one
            team_id, old_team = cur_row[0], old_row[0]
            _, last_old = span(old_team)
            when = (last_old or date.today()) + timedelta(days=1)
            cur.execute("DELETE FROM team_names WHERE team_id = %s", (old_team,))
            cur.execute("UPDATE matches SET blue_team_id = %s WHERE blue_team_id = %s", (team_id, old_team))
            cur.execute("UPDATE matches SET orange_team_id = %s WHERE orange_team_id = %s", (team_id, old_team))
            cur.execute("UPDATE championships SET team_id = %s WHERE team_id = %s", (team_id, old_team))
            cur.execute("UPDATE team_logos SET team_id = %s WHERE team_id = %s", (team_id, old_team))
            cur.execute("DELETE FROM teams WHERE id = %s", (old_team,))
            cur.execute("UPDATE team_names SET valid_from = %s, dates_estimated = TRUE WHERE id = %s", (when, cur_row[1]))
            cur.execute("INSERT INTO team_names (team_id, name, valid_to, dates_estimated) VALUES (%s,%s,%s,TRUE)", (team_id, old_row[2], when))
            print(f"{old!r} merged into {cur_row[2]!r}: renamed on {when} (day after its last match)")
            continue
        team_id = (cur_row or old_row)[0]
        first, last = span(team_id)
        first = first or date(2025, 1, 1)
        last = max(last or date.today(), first)
        if old_row:                                    # only the former name exists: add the new one
            when = last + timedelta(days=rng.randint(1, max((date.today() - last).days, 1)))   # renamed after its last known match
            cur.execute("UPDATE team_names SET valid_to = %s, dates_estimated = TRUE WHERE id = %s", (when, old_row[1]))
            cur.execute("INSERT INTO team_names (team_id, name, valid_from, dates_estimated) VALUES (%s,%s,%s,TRUE)", (team_id, current, when))
        else:                                          # only the current name exists: add the former one
            when = first + timedelta(days=rng.randint(0, max((last - first).days, 0)))
            cur.execute("UPDATE team_names SET valid_from = %s, dates_estimated = TRUE WHERE id = %s", (when, cur_row[1]))
            cur.execute("INSERT INTO team_names (team_id, name, valid_to, dates_estimated) VALUES (%s,%s,%s,TRUE)", (team_id, old, when))
        print(f"{old!r} -> {current!r}: renamed on {when} (placeholder date)")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
