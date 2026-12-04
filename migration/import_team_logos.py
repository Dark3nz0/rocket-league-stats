"""Import team logos from a public Google Drive folder into team_logos (idempotent, no dates).

  python import_team_logos.py --folder-id <id> [--dry-run] [--create-missing]

File name convention:  <team name>[ Alterno|Alt]_<logo|represent>.<ext>
  logo       -> kind LOGO   (soccer-badge style)      represent -> kind SCENE
  " Alterno"/" Alt" in the name -> the alternate (second) one: LOGO_ALT / SCENE_ALT
Each file becomes a URL asset (https://drive.google.com/uc?export=view&id=<file id>); nothing is downloaded.
Teams are matched ignoring case, accents, a leading Los/Las/El and a trailing s, and through the optional
hint file (`team_name_fixes`, `team_former_names`). Files whose team is unknown are listed; with
--create-missing a named team is created for them.
"""
import argparse
import html
import json
import os
import re
import urllib.request

import psycopg2

from migrate_sqlite_to_pg import DEFAULT_DSN, DEFAULT_SQLITE, _norm_team

NAME_RE = re.compile(r"^(.+?)(?: (Alterno|Alt))?_(represent|logo)\.\w+$", re.I)


def list_folder(folder_id):
    url = f"https://drive.google.com/embeddedfolderview?id={folder_id}"
    page = urllib.request.urlopen(url, timeout=60).read().decode("utf-8", "replace")
    items = re.findall(r'<a href="https://drive.google.com/file/d/([\w-]+)/view[^"]*"[^>]*>.*?'
                       r'<div class="flip-entry-title">(.*?)</div>', page, re.S)
    return [(i, html.unescape(n)) for i, n in items]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--folder-id", required=True)
    ap.add_argument("--dsn", default=DEFAULT_DSN)
    ap.add_argument("--hint", default=os.path.join(os.path.dirname(DEFAULT_SQLITE), "names_hint.json"))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--create-missing", action="store_true")
    args = ap.parse_args()

    fixes, former = {}, {}
    if os.path.exists(args.hint):
        h = json.load(open(args.hint))
        fixes = {k.lower(): v for k, v in h.get("team_name_fixes", {}).items()}
        former = {k.lower(): v for k, v in h.get("team_former_names", {}).items()}

    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT team_id, name FROM team_names")
    index = {}
    for tid, name in cur.fetchall():
        index.setdefault(_norm_team(name), tid)

    added = skipped = 0
    missing, bad = [], []
    for fid, fname in list_folder(args.folder_id):
        m = NAME_RE.match(fname)
        if not m:
            bad.append(fname)
            continue
        team, alt, what = m.group(1).strip(), bool(m.group(2)), m.group(3).lower()
        canon = fixes.get(team.lower()) or former.get(team.lower()) or team
        kind = ("LOGO" if what == "logo" else "SCENE") + ("_ALT" if alt else "")
        tid = index.get(_norm_team(canon))
        if tid is None:
            if not args.create_missing:
                missing.append(fname)
                continue
            cur.execute("INSERT INTO teams DEFAULT VALUES RETURNING id")
            tid = cur.fetchone()[0]
            cur.execute("INSERT INTO team_names (team_id, name) VALUES (%s,%s)", (tid, canon))
            index[_norm_team(canon)] = tid
        url = f"https://drive.google.com/uc?export=view&id={fid}"
        cur.execute("""INSERT INTO assets (provider_code, storage_key) VALUES ('URL', %s)
                       ON CONFLICT (provider_code, storage_key) DO UPDATE SET storage_key = EXCLUDED.storage_key
                       RETURNING id""", (url,))
        aid = cur.fetchone()[0]
        cur.execute("SELECT 1 FROM team_logos WHERE team_id = %s AND kind_code = %s", (tid, kind))
        if cur.fetchone():
            skipped += 1
            continue
        cur.execute("INSERT INTO team_logos (team_id, kind_code, asset_id, description) VALUES (%s,%s,%s,%s)",
                    (tid, kind, aid, fname))
        added += 1
    print(f"logos added: {added}; already had that kind: {skipped}")
    print(f"unparsed file names: {bad}")
    print(f"files whose team is unknown ({len(missing)}): {missing}")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
