"""Merge duplicate teams that are the same squad (typos, the same roster entered twice).

  python merge_teams.py [--dry-run]

Reads `team_merges` {name of the team to remove: name of the team to keep} from the hint file. Names are matched
exactly (ignoring case). Matches, championships, logos, record entries and members move to the kept team; the
removed team and its names disappear. A pair is skipped when either name is missing or ambiguous, so reruns are safe.
This is not a rename: use `team_former_names` (apply_former_names.py) when the squad really changed its name.
"""
import argparse
import json
import os

import psycopg2

from migrate_sqlite_to_pg import DEFAULT_DSN, DEFAULT_SQLITE


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--hint", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "names_hint.json"))
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    merges = json.load(open(args.hint)).get("team_merges", {})
    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT set_config('app.actor', 'etl-merge-teams', true)")

    def find(name):
        cur.execute("SELECT DISTINCT team_id FROM team_names WHERE lower(name) = lower(%s)", (name,))
        ids = [r[0] for r in cur.fetchall()]
        return ids[0] if len(ids) == 1 else None

    for drop_name, keep_name in merges.items():
        drop, keep = find(drop_name), find(keep_name)
        if drop is None or keep is None or drop == keep:
            print(f"skip {drop_name!r} -> {keep_name!r}: missing, ambiguous or already one team")
            continue
        moved = {}
        for table, col in (("matches", "blue_team_id"), ("matches", "orange_team_id"), ("championships", "team_id"),
                           ("team_logos", "team_id"), ("record_entries", "team_id")):
            cur.execute(f"UPDATE {table} SET {col} = %s WHERE {col} = %s", (keep, drop))
            moved[f"{table}.{col}"] = cur.rowcount
        cur.execute("INSERT INTO team_members (team_id, player_id, source) SELECT %s, player_id, source FROM team_members "
                    "WHERE team_id = %s ON CONFLICT DO NOTHING", (keep, drop))
        cur.execute("DELETE FROM teams WHERE id = %s", (drop,))   # names and old members cascade
        print(f"merged team {drop} ({drop_name!r}) into {keep} ({keep_name!r}): {moved}")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
