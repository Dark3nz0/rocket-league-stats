"""Load hand-kept profile data: skill ratings and the old record sheet (optional, idempotent).

  python seed_profile_data.py [--file ../legacy/data/profile_seed.json] [--dry-run]

File shape: {"rated_on": "YYYY-MM-DD", "skills": {player: {SKILL_CODE: 0..5}},
             "records": [{"code", "value", "text", "holder"}]}
Skill ratings are upserted per (player, skill, date). Record rows become `record_entries` (claims); a claim is
skipped when an identical one (code, value, text, holder) already exists. Holders that are player names are
linked to the player; anything else stays as text (teams, groups, "nobody remembers").
"""
import argparse
import json
import os

import psycopg2

from migrate_sqlite_to_pg import DEFAULT_DSN

HERE = os.path.dirname(os.path.abspath(__file__))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--file", default=os.path.join(HERE, "..", "legacy", "data", "profile_seed.json"))
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    data = json.load(open(args.file))
    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT lower(name), id FROM players")
    players = dict(cur.fetchall())
    n_rat = n_rec = 0
    for name, ratings in data.get("skills", {}).items():
        pid = players.get(name.lower())
        if pid is None:
            print(f"skip skills: unknown player {name!r}")
            continue
        for code, value in ratings.items():
            cur.execute("""INSERT INTO player_skill_ratings (player_id, skill_code, rating, rated_on)
                           VALUES (%s,%s,%s,%s)
                           ON CONFLICT (player_id, skill_code, rated_on) DO UPDATE SET rating = EXCLUDED.rating""",
                        (pid, code, value, data["rated_on"]))
            n_rat += 1
    for r in data.get("records", []):
        holder = (r.get("holder") or "").strip() or None
        cur.execute("""SELECT 1 FROM record_entries WHERE record_code = %s AND value_numeric IS NOT DISTINCT FROM %s
                       AND value_text IS NOT DISTINCT FROM %s AND holder_text IS NOT DISTINCT FROM %s""",
                    (r["code"], r.get("value"), r.get("text"), holder))
        if cur.fetchone() or (r.get("value") is None and not r.get("text")):
            continue
        cur.execute("""INSERT INTO record_entries (record_code, value_numeric, value_text, holder_text, player_id, notes)
                       VALUES (%s,%s,%s,%s,%s,'old record sheet')""",
                    (r["code"], r.get("value"), r.get("text"), holder, players.get((holder or "").lower())))
        n_rec += 1
    print(f"skill ratings upserted: {n_rat}; record claims inserted: {n_rec}")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
