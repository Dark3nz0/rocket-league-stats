# Rocket League Stats

Tracking, statistics and dashboards for our Thursday-night Rocket League sessions. It replaces a hand-kept
spreadsheet with a normalized PostgreSQL database and a REST API, so every match, player, team and final is
recorded once and every number (wins, goals, saves, roscas, mazapans, streaks, finals...) is derived from it,
by player or by team, for any week, quarter or year.

**Status:** the foundation is merged and the real history is imported (SQLite, spreadsheets and the SQL Server backup
reconciled into one database). The Discord bot captures matches live. Dashboards (`frontend/`, read-only first version) and screenshot reading (local Python OCR or Claude vision, drafts you confirm) exist; replay tools and the capture area of the web app are next (see the [roadmap](docs/ROADMAP.md)).

## What it keeps
- Every match: date, mode, teams, score, final or not, screenshot, notes, "was ahead" flags (for mazapan)
- Every player in every match: points, goals, assists, saves, shots, own goals, MVP (bots tracked individually, outside teams)
- Teams with several names and logos over time (a logo and a scene), including teams nobody has named yet
- Finals ("la final final"): the winner is crowned, named and given a logo, with finals-only statistics
- Player skill grades (nine skills, 0 to 5, with history), player logos over time, and a wall of records (computed where the data allows, hand-entered otherwise)
- Side tournaments (one-day fun events: name, formats, Challonge link, rules, logo); they never track stats
- A change log of every edit

More detail and the dashboards this enables: [docs/SHOWCASE.md](docs/SHOWCASE.md).

## Principles
1. **Two things never change: the PostgreSQL schema and the REST contract.** Everything else (backend language, frontend, storage for images, hosting) is replaceable. Today: Java 21 + Spring Boot for the API, React + TypeScript planned for the web UI.
2. **The blueprint is executable.** The schema (`db/migrations`), the contract (`spec/openapi.json`) and the BDD scenarios (`conformance/`) define the system; any implementation that passes them is correct. See [docs/BLUEPRINT.md](docs/BLUEPRINT.md).
3. **Facts are stored, metrics are derived.** Winner, rosca, super rosca, mazapan, streaks, totals and period comparisons are SQL views, never copied columns.
4. **One door for data.** Manual entry, screenshots and replay tools will all go through the same ingestion rules.
5. **Ready for later:** roles and login are wired but dormant, images can move between local folder, links and S3, and the stack runs on a Mac, a Raspberry Pi or a cloud host (multi-arch Docker images).

## Repository layout
```
bot/                Discord bot (Python), talks only to the REST API
db/migrations/     PostgreSQL schema, plain SQL (Flyway format). Fixed, shared by every implementation
spec/              openapi.json (REST contract, fixed) + tool to export it and detect drift
conformance/       BDD scenarios any implementation must pass (black-box, needs only BASE_URL)
backend/           Reference implementation: Spring Boot 3.3 / Java 21 (replaceable)
migration/         One-off import of the legacy sources (SQLite, SQL Server backup, sheets, Drive logos) with a reconciliation report
scripts/           Runbook: session.sh (start/stop/restart/status/logs/doctor/update/backup/...), api.sh (curl with the admin token)
docs/              Plan, roadmap, architecture, decisions (see below)
legacy/            Material from outside this system: old schema, database files, stored procedures, old or toy code (reference only)
docker-compose.yml PostgreSQL + daily backup sidecar + backend (+ Discord bot with `--profile bot`, dashboards with `--profile web`)
```

## Quick start
Full tool installation for Linux/macOS: [docs/CONTRIBUTING-SETUP.md](docs/CONTRIBUTING-SETUP.md). Docker is required (any runtime: Docker Engine, Colima, Docker Desktop, Rancher Desktop, OrbStack...).

```sh
cp .env.example .env
docker compose up -d --build            # Postgres + backups + API
open http://localhost:8080/swagger-ui.html

# verify the running API against the blueprint
pip install -r conformance/requirements.txt
BASE_URL=http://localhost:8080 behave conformance/features
python spec/tools/openapi.py check http://localhost:8080
```

Import the legacy data. The inputs are git-ignored and live in `legacy/data/` (`rocket_ia.db`, `mssql/*.csv` exported from the SQL Server backup, optional hint files). Everything, in dependency order, on an empty database:
```sh
cd migration && pip install -r requirements.txt
python profile_sqlite.py                                   # look at the real data first
python migrate_sqlite_to_pg.py --dry-run --me <your player name>
sh load_all.sh <your player name> <team logos Drive folder id> [<player logos folder id>]
```
`load_all.sh` runs the SQLite ETL, skills and record claims, the SQL Server gap fill, declared teams, former team names, team logos, player logos and side tournaments. Each script is idempotent and can also be run alone. If a local Postgres already uses port 5432, set `POSTGRES_HOST_PORT` in `.env` (see [setup](docs/CONTRIBUTING-SETUP.md)) and export `POSTGRES_PORT` for the scripts.

Optional inputs in `legacy/data/` (all git-ignored; the database, not these files, is the source of truth): `names_hint.json` (spelling cleanup and logo aliases), `champions_sheet.json` (title list: within 3 days of a legacy title the sheet date wins, titles missing from the sheet are kept and reported), `profile_seed.json` (skill grades and the old record sheet) and `tournaments.json` (side tournaments).
The report lists anything that did not reconcile with the old summary tables, and `migration/out/etl_issues.csv` lists every row that needs a decision.

## Documentation
| Document | Read it to... |
|---|---|
| [docs/SHOWCASE.md](docs/SHOWCASE.md) | see what is tracked and which dashboards come almost for free |
| [docs/SYSTEM-OVERVIEW.md](docs/SYSTEM-OVERVIEW.md) | understand how it works: data model, metric definitions, API, extension points |
| [docs/SRC-4-STORED-PROCEDURES.md](docs/SRC-4-STORED-PROCEDURES.md) | what happened to each of the 28 old stored procedures, and why the database keeps no logic ([ADR 0003](docs/adr/0003-no-logic-in-the-database.md)) |
| [docs/API.md](docs/API.md) | how the REST contract is documented (OpenAPI file, Swagger UI, rules, tests) and how estimated dates work |
| [claude-code-guide/](claude-code-guide/README.md) | how this project was built with Claude Code, plus a reusable playbook and templates for other teams |
| [docs/ER-DIAGRAM.md](docs/ER-DIAGRAM.md) | see every table, column and foreign key of the database |
| [docs/CAPTURE-GUIDE.md](docs/CAPTURE-GUIDE.md) | how to record a match in Discord with typed commands and screenshots, for players (no technical knowledge needed) |
| [docs/discord-bot/COMMANDS.md](docs/discord-bot/COMMANDS.md) | the Discord bot: every command and who may use it |
| [docs/VISUAL-OVERVIEW.md](docs/VISUAL-OVERVIEW.md) | pictures: architecture, how a match gets in, roadmap, main tables |
| [docs/BLUEPRINT.md](docs/BLUEPRINT.md) | know what is fixed, the business rules, and how to rebuild it in another stack |
| [docs/ROADMAP.md](docs/ROADMAP.md) | see what comes next and what is deliberately not being done yet |
| [docs/PROGRESS.md](docs/PROGRESS.md) | charts of how far the project is, by area and over time (generated) |
| [docs/TASKS.md](docs/TASKS.md) | pick a task (granular, with dependencies) and find the open product questions |
| [docs/CONTRIBUTING-SETUP.md](docs/CONTRIBUTING-SETUP.md) | set up your machine |
| [docs/REVIEW.md](docs/REVIEW.md) | see why the schema and migration are shaped the way they are |
| [docs/adr/](docs/adr) | read the architecture decisions |
| [legacy/README.md](legacy/README.md) | find (and add) old schemas, database files, stored procedures and old or toy code, with an index of what each is |
| [conformance/README.md](conformance/README.md) | write or run behaviour scenarios |

## Contributing
Have a file from the previous system, a stored procedure or a toy version? Put it under `legacy/` (never the repo root) and add a row to its index.

One task = one pull request; branch names like `feat/<task-id>-short-name`. Commits and PR titles use `type: Subject` (feat, fix, refactor, chore, perf, ci, ops, build, docs, style, revert, test; subject max 50 characters, imperative, capitalized, no period): [commit rules](docs/CONTRIBUTING-SETUP.md#3-commit-messages). The pull request template has the
blueprint checklist: behaviour change means a scenario, API change means `python spec/tools/openapi.py export`,
schema change means a new migration file. `V1` was edited in place while no shared database existed; it is now frozen, so every schema change from here is a new file with the next number (see `db/migrations`).
