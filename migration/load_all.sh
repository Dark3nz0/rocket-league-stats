#!/bin/sh
# Full legacy load into an empty database, in the order the steps depend on each other.
# Needs legacy/data/{rocket_ia.db, mssql/*.csv, names_hint.json, champions_sheet.json, profile_seed.json}
# and POSTGRES_* variables (host/port of the database). usage: load_all.sh <your player name> <drive folder id>
set -e
ME=$1; FOLDER=$2
[ -n "$ME" ] && [ -n "$FOLDER" ] || { echo "usage: load_all.sh <your player name> <drive folder id>" >&2; exit 2; }
python migrate_sqlite_to_pg.py --me "$ME" || [ $? -eq 2 ]   # exit 2 only means "reconciliation differences", expected
python seed_profile_data.py                            # skill grades, old record sheet
python import_sqlserver_gap.py                         # matches/players the SQL Server backup has, names, 2026-12-03
python create_declared_teams.py                        # teams that exist only on paper, with their members
python fix_known_data_issues.py                       # corrects the mixed-up 2025-06-12 matches (DQ-3)
python merge_teams.py                                  # same squad entered twice (hint team_merges)
python apply_former_names.py                           # former team names (placeholder dates)
python import_team_logos.py --folder-id "$FOLDER"      # logos and scenes from the Drive folder
python import_player_logos.py --folder-id "${3:-1hKFDUdYHPr29vbmsU4oN9522kYXC2UcB}"   # representative player logos
python seed_tournaments.py                             # side tournaments + their logos (legacy/data/tournaments.json)
