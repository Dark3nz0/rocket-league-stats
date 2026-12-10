# Legacy and reference material

Things that come from **outside this system**: the previous system's schema, database files, stored procedures,
scripts, a local toy version, notes. They are kept here so any team member can find them and the migration can
use them. **Nothing in this folder is built, deployed or part of the blueprint.**

Rules
1. Put new material in the matching subfolder, never in the repository root.
2. Add a row to the index below in the same pull request (what it is, where it came from, who owns it, status).
3. Read-only reference: do not "fix" legacy files. If something is needed in the new system, reimplement it there and link it from the index.
4. No secrets or personal data. Database files and dumps are git-ignored by default (see `data/`); share them through the team's agreed private location and note it in the index.
5. Anything that contains real match data (a `.db` file, a dump) stays out of git unless the team decides otherwise (open question Q10 in `docs/TASKS.md`).

## Folders
| Folder | Put here | Tracked in git |
|---|---|---|
| `schema/` | Schema files (DDL) of previous systems | yes |
| `data/` | Database files, dumps, spreadsheets exports (e.g. `rocket_ia.db`) | **no**, git-ignored |
| `sql/` | Stored procedures, queries, views from previous systems | yes |
| `code/` | Old or experimental code: scripts, a local toy version of the system, prototypes. One subfolder per project, each with its own short README | yes (no data, no secrets) |
| `docs/` | Notes, screenshots of the old spreadsheet, rules the group used to follow | yes |

## Index
| Item | Path | Origin | Used by | Status |
|---|---|---|---|---|
| SQLite schema of the previous system | `schema/rocket_ia.db.sql` | previous system built outside this repo | `migration/` (the ETL reads this system's tables) | reference |
| SQLite database with all matches so far | `data/rocket_ia.db` (not in git) | previous system; owner: the group admin | `migration/profile_sqlite.py`, `migration/migrate_sqlite_to_pg.py` | needed for task P1-1; place it here |
| Stored procedures of the SQL Server project | `sql/tournament_stored_procedures.sql` | the `backuptournament20261204` database | `migration/import_sqlserver_gap.py` (data); procedures ported as views and endpoints (task SRC-4, see `docs/SRC-4-STORED-PROCEDURES.md`) | reference |
| SQL Server backup of that project | `data/backuptournament20261204` and the corrected `data/backuptournament20261209` (not in git) | another project of the group | `migration/export_sqlserver.sh`, `migration/import_sqlserver_gap.py` | imported (see REAL-DATA-FINDINGS) |
| Local toy version, other scripts | `code/` | to be added by team members | - | none yet |

## How the migration finds the data
`migration/profile_sqlite.py` and `migration/migrate_sqlite_to_pg.py` default to `legacy/data/rocket_ia.db`. Pass `--sqlite <path>` (or the path as first argument to the profiler) to use another file.

## SQL Server backup `data/backuptournament20261204` (git-ignored, superseded by 20261209 below)
Native SQL Server backup of another project (database `Tournament`, up to 2026-12-03); its stored procedures are in `sql/tournament_stored_procedures.sql`. To open it on Apple Silicon, SQL Server needs x86 emulation that the default Colima VM cannot do, so use a second Colima profile with Rosetta:
```sh
colima start mssql --vm-type vz --vz-rosetta --cpu 4 --memory 6 --disk 20
docker --context colima-mssql run -d --name rl_mssql --platform linux/amd64 -e ACCEPT_EULA=Y \
  -e MSSQL_SA_PASSWORD='<strong password>' -p 1434:1433 -v "$PWD/legacy/data:/bak:ro" mcr.microsoft.com/mssql/server:2022-latest
docker --context colima-mssql exec rl_mssql /opt/mssql-tools18/bin/sqlcmd -C -S localhost -U sa -P '<password>' \
  -Q "RESTORE DATABASE Tournament FROM DISK='/bak/backuptournament20261204' WITH MOVE 'Tournament' TO '/var/opt/mssql/data/Tournament.mdf', MOVE 'Tournament_log' TO '/var/opt/mssql/data/Tournament_log.ldf', REPLACE"
colima stop mssql        # when done; the main profile and its containers are untouched
```
What it contains and how it compares to the other sources: [docs/REAL-DATA-FINDINGS.md](../docs/REAL-DATA-FINDINGS.md).

The corrected backup `data/backuptournament20261209` restores the same way (use `RESTORE DATABASE Tournament2 ... WITH MOVE 'Tournament' TO '/var/opt/mssql/data/T2.mdf', MOVE 'Tournament_log' TO '/var/opt/mssql/data/T2_log.ldf'` to keep both side by side; `RESTORE FILELISTONLY` shows the logical names). It adds `Team.Color` (`A` blue, `N` orange), `Team.Final` and `PlayerCat.ShortCode`. Its CSVs live in `data/mssql_20261209/`. Read `Player.TeamId` as `Team.Id`, falling back to the `TeamCat` id plus the match date (see REAL-DATA-FINDINGS).

Export the tables to CSV for the importer (`migration/import_sqlserver_gap.py` reads `legacy/data/mssql/`): `migration/export_sqlserver.sh colima-mssql rl_mssql '<password>'`.
