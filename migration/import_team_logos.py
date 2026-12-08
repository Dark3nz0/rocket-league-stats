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
    ap.add_argument("--suggest", action="store_true", help="print the closest known team names for unmatched files")
    ap.add_argument("--create-missing", action="store_true")
    args = ap.parse_args()

    fixes, former, aliases, player_files = {}, {}, {}, {}
    if os.path.exists(args.hint):
        h = json.load(open(args.hint))
        fixes = {k.lower(): v for k, v in h.get("team_name_fixes", {}).items()}
        former = {k.lower(): v for k, v in h.get("team_former_names", {}).items()}
        aliases = {k.lower(): v for k, v in h.get("team_logo_aliases", {}).items()}
        player_files = {k.lower(): v for k, v in h.get("player_logo_files", {}).items()}

    pg = psycopg2.connect(args.dsn)
    cur = pg.cursor()
    cur.execute("SELECT team_id, name FROM team_names")
    index, index_names = {}, []
    for tid, name in cur.fetchall():
        index.setdefault(_norm_team(name), tid)
        index_names.append(name)

    added = skipped = 0
    missing, bad, skipped_files = [], [], []
    for fid, fname in list_folder(args.folder_id):
        m = NAME_RE.match(fname)
        if not m:
            bad.append(fname)
            continue
        team, alt, what = m.group(1).strip(), bool(m.group(2)), m.group(3).lower()
        if team.lower() in player_files:            # a logo that belongs to one player, not a team
            who = player_files[team.lower()]
            cur.execute("SELECT id FROM players WHERE lower(name) = lower(%s)", (who,))
            pr = cur.fetchone()
            pkind = "LOGO" if what == "logo" else "SCENE"
            if pr:
                cur.execute("""INSERT INTO assets (provider_code, storage_key) VALUES ('URL', %s)
                               ON CONFLICT (provider_code, storage_key) DO UPDATE SET storage_key = EXCLUDED.storage_key
                               RETURNING id""", (f"https://drive.google.com/uc?export=view&id={fid}",))
                paid = cur.fetchone()[0]
                cur.execute("SELECT 1 FROM player_logos WHERE player_id = %s AND kind_code = %s", (pr[0], pkind))
                if not cur.fetchone():
                    cur.execute("INSERT INTO player_logos (player_id, kind_code, asset_id, description) VALUES (%s,%s,%s,%s)",
                                (pr[0], pkind, paid, fname))
                    added += 1
            continue
        is_former = team.lower() in former
        alias_hit = aliases.get(team.lower())
        canon = fixes.get(team.lower()) or former.get(team.lower()) or alias_hit or team
        if alias_hit and not alt:
            # a variant file name of a team that may already have this kind: keep it as the alternate
            pass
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
        # a logo filed under a former name ends the day the team was renamed; the current one starts that day
        cur.execute("SELECT MAX(valid_to) FROM team_names WHERE team_id = %s AND valid_to IS NOT NULL", (tid,))
        renamed_on = cur.fetchone()[0]
        cur.execute("SELECT id, valid_from, valid_to, asset_id FROM team_logos WHERE team_id = %s AND kind_code = %s", (tid, kind))
        have = cur.fetchall()
        if any(r[3] == aid for r in have):
            skipped += 1
            skipped_files.append(f"{fname} (already attached as {kind})")
            continue
        if is_former and renamed_on:
            cur.execute("UPDATE team_logos SET valid_from = %s, dates_estimated = TRUE WHERE team_id = %s AND kind_code = %s "
                        "AND valid_from IS NULL AND valid_to IS NULL AND asset_id <> %s", (renamed_on, tid, kind, aid))
            cur.execute("INSERT INTO team_logos (team_id, kind_code, asset_id, description, valid_to, dates_estimated) "
                        "VALUES (%s,%s,%s,%s,%s,TRUE)",
                        (tid, kind, aid, fname, renamed_on))
        elif renamed_on and have and all(r[2] is not None for r in have):
            cur.execute("INSERT INTO team_logos (team_id, kind_code, asset_id, description, valid_from, dates_estimated) "
                        "VALUES (%s,%s,%s,%s,%s,TRUE)",
                        (tid, kind, aid, fname, renamed_on))
        elif have and (alias_hit or not is_former) and not kind.endswith("_ALT"):
            alt_kind = kind + "_ALT"
            cur.execute("SELECT 1 FROM team_logos WHERE team_id = %s AND kind_code = %s", (tid, alt_kind))
            if cur.fetchone():
                skipped += 1
                skipped_files.append(f"{fname} (team '{canon}' already has {kind} and {alt_kind})")
                continue
            cur.execute("INSERT INTO team_logos (team_id, kind_code, asset_id, description) VALUES (%s,%s,%s,%s)",
                        (tid, alt_kind, aid, fname))
        elif have:
            skipped += 1
            skipped_files.append(f"{fname} (team '{canon}' already has {kind})")
            continue
        else:
            cur.execute("INSERT INTO team_logos (team_id, kind_code, asset_id, description) VALUES (%s,%s,%s,%s)",
                        (tid, kind, aid, fname))
        added += 1
    print(f"logos added: {added}; already had that kind: {skipped}")
    print(f"skipped: {skipped_files}")
    print(f"unparsed file names: {bad}")
    if args.suggest:
        import difflib
        names = sorted({n for n in index_names})
        for f in missing:
            base = NAME_RE.match(f).group(1)
            print(f"  {f} -> {difflib.get_close_matches(base, names, n=3, cutoff=0.5)}")
    print(f"files whose team is unknown ({len(missing)}): {missing}")
    if args.dry_run:
        pg.rollback()
        print("DRY RUN: rolled back")
    else:
        pg.commit()


if __name__ == "__main__":
    main()
