"""Import player logos from a public Drive folder into player_logos (idempotent, no dates).

  python import_player_logos.py --folder-id <id> [--dry-run]

File names: "<Player>.<ext>" -> LOGO, "<Player> Bio.<ext>" -> LOGO_ALT (assumption: the Bio picture is the alternate).
Short names map to players via the `player_logo_names` hint (default: Pp->Pepe, Vic->Vict0r03, Ozz->KraneOzz is NOT
assumed; unknown names are listed). If the player already has a logo of that kind, the file is stored as the older one (placeholder end date).
Each file becomes a URL asset; nothing is downloaded.
"""
import argparse
import json
import os
import re

import psycopg2

from import_team_logos import list_folder
from migrate_sqlite_to_pg import DEFAULT_DSN, DEFAULT_SQLITE

OLD_UNTIL = "2025-01-01"   # placeholder: nobody tracked when the logo changed
DEFAULT_NAMES = {"pp": "Pepe", "vic": "Vict0r03"}
NAME_RE = re.compile(r"^(.+?)(?: (Bio))?\.\w+$", re.I)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--folder-id", required=True)
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--hint", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "names_hint.json"))
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    names = dict(DEFAULT_NAMES)
    if os.path.exists(args.hint):
        names.update({k.lower(): v for k, v in json.load(open(args.hint)).get("player_logo_names", {}).items()})
    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    added = 0
    for fid, fname in list_folder(args.folder_id):
        m = NAME_RE.match(fname)
        who = names.get(m.group(1).strip().lower(), m.group(1).strip())
        kind = "LOGO_ALT" if m.group(2) else "LOGO"
        cur.execute("SELECT id FROM players WHERE lower(name) = lower(%s) AND NOT is_bot", (who,))
        row = cur.fetchone()
        if not row:
            print(f"no player '{who}' for file {fname}")
            continue
        if args.dry_run:
            print(f"{fname} -> {who} {kind}")
            continue
        cur.execute("""INSERT INTO assets (provider_code, storage_key) VALUES ('URL', %s)
                       ON CONFLICT (provider_code, storage_key) DO UPDATE SET storage_key = EXCLUDED.storage_key
                       RETURNING id""", (f"https://drive.google.com/uc?export=view&id={fid}",))
        aid = cur.fetchone()[0]
        cur.execute("SELECT asset_id FROM player_logos WHERE player_id=%s AND kind_code=%s", (row[0], kind))
        have = cur.fetchall()
        if any(r[0] == aid for r in have):
            continue
        if have:
            # the player already has one of this kind: the file becomes the OLD logo, ending on a placeholder date
            cur.execute("UPDATE player_logos SET valid_from = %s WHERE player_id=%s AND kind_code=%s "
                        "AND valid_from IS NULL AND valid_to IS NULL", (OLD_UNTIL, row[0], kind))
            cur.execute("INSERT INTO player_logos (player_id, kind_code, asset_id, description, valid_to) "
                        "VALUES (%s,%s,%s,%s,%s)", (row[0], kind, aid, fname, OLD_UNTIL))
        else:
            cur.execute("INSERT INTO player_logos (player_id, kind_code, asset_id, description) VALUES (%s,%s,%s,%s)",
                        (row[0], kind, aid, fname))
        added += 1
    pg.commit()
    print(f"player logos added: {added}")


if __name__ == "__main__":
    main()
