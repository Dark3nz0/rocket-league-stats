"""Load side tournaments (no stats) and their logos from a Drive folder (idempotent).

  python seed_tournaments.py [--json ../legacy/data/tournaments.json] [--dry-run]

The JSON (git-ignored) holds: image_folder_id and tournaments[{name, formats[INDIVIDUAL|PAIRS|TEAMS], url,
organizer, rules, images[file names, first one that exists wins]}]. Re-running updates rows by name.
"""
import argparse
import json
import os
import random
import unicodedata
from datetime import date, timedelta

import psycopg2

from import_team_logos import list_folder
from migrate_sqlite_to_pg import DEFAULT_DSN, DEFAULT_SQLITE


FIRST_DAY = date(2024, 12, 29)   # first match of the backup; side tournaments are placed between then and today


def norm(s):
    return unicodedata.normalize("NFC", s).lower()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "tournaments.json"))
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    data = json.load(open(args.json, encoding="utf-8"))
    files = {norm(n): i for i, n in list_folder(data["image_folder_id"])}
    used = set()
    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    created = updated = 0
    for t in data["tournaments"]:
        fid = next((files[norm(i)] for i in t.get("images", []) if norm(i) in files), None)
        used.update(norm(i) for i in t.get("images", []))
        if fid is None:
            print("no logo file for", t["name"])
        aid = None
        if fid and not args.dry_run:
            cur.execute("""INSERT INTO assets (provider_code, storage_key) VALUES ('URL', %s)
                           ON CONFLICT (provider_code, storage_key) DO UPDATE SET storage_key = EXCLUDED.storage_key
                           RETURNING id""", (f"https://drive.google.com/uc?export=view&id={fid}",))
            aid = cur.fetchone()[0]
        if args.dry_run:
            continue
        cur.execute("SELECT id FROM tournaments WHERE lower(name) = lower(%s)", (t["name"],))
        row = cur.fetchone()
        if row:
            tid = row[0]
            cur.execute("""UPDATE tournaments SET challonge_url=%s, organizer=%s, rules=%s,
                           logo_asset_id=COALESCE(%s, logo_asset_id) WHERE id=%s""",
                        (t["url"], t.get("organizer"), t["rules"], aid, tid))
            updated += 1
        else:
            cur.execute("""INSERT INTO tournaments (name, challonge_url, organizer, rules, logo_asset_id)
                           VALUES (%s,%s,%s,%s,%s) RETURNING id""",
                        (t["name"], t["url"], t.get("organizer"), t["rules"], aid))
            tid = cur.fetchone()[0]
            created += 1
        # nobody tracked the day: a reproducible random past date, flagged so the real one can replace it later
        cur.execute("SELECT held_on FROM tournaments WHERE id = %s", (tid,))
        if cur.fetchone()[0] is None:
            day = FIRST_DAY + timedelta(days=random.Random(f"tournament:{t['name'].lower()}").randint(
                0, (date.today() - FIRST_DAY).days - 1))
            cur.execute("UPDATE tournaments SET held_on = %s, held_on_estimated = TRUE WHERE id = %s", (day, tid))
        cur.execute("DELETE FROM tournament_format_links WHERE tournament_id = %s", (tid,))
        for f in t["formats"]:
            cur.execute("INSERT INTO tournament_format_links VALUES (%s,%s)", (tid, f))
    pg.commit()
    print(f"tournaments: {created} created, {updated} updated")
    unused = [n for n in files if n not in used]
    if unused:
        print("logo files not attached to any tournament:", ", ".join(unused))


if __name__ == "__main__":
    main()
