# Task Plan (for review)

Rules: one task = one PR, ideally under a day. `Deps` lists task IDs that must be merged first.
Tasks in the same phase with no shared deps can run in parallel. "AC" = acceptance criteria.
Status legend: DONE = already in the repo (scaffold PR), TODO = open, ASK = blocked on a decision in section 4.

## 1. Phase 0 - Repo foundation

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| P0-1 | Folder structure, compose, env template, gitignore | - | `docker compose config` valid | DONE |
| P0-2 | V1 normalized schema | - | applies clean on PG16; views queryable | DONE |
| P0-3 | Spring skeleton: entities, repos, ingestion port, controllers, stats query | P0-2 | `mvn package` passes; app boots, Flyway + Hibernate validate OK | DONE |
| P0-4 | Run `docker compose up` on a Mac and fix whatever breaks (healthcheck, backend startup order, ports) | P0-1,3 | stack up from clean clone using README only | DONE (Colima, conformance 52/52) |
| P0-5 | CI: `mvn verify` on PR (GitHub Actions) + Python lint for migration | P0-3 | required check on `main` | TODO |
| P0-6 | Branch protection + CODEOWNERS review per folder (`backend/`, `migration/`, `frontend/`) | - | rules active | TODO |
| P0-7 | CI check of commit messages and PR title (commitlint or a small script): `type: Subject`, 50-character subject, no trailing period | P0-5 | bad message fails the check | TODO |

## 1b. Blueprint and portability (see [BLUEPRINT.md](BLUEPRINT.md))

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| BP-1 | Shared migrations folder, OpenAPI export + drift check, conformance suite (39 scenarios), CI workflow | - | suite green locally on the reference implementation | DONE |
| BP-2 | Verify `.github/workflows/conformance.yml` on a real PR and make it a required check | P0-6 | red when a scenario or the contract breaks | TODO |
| BP-3 | Close the "Gap" lines in BLUEPRINT.md with scenarios (pagination, ingestion source, one final per date, asset upload/migrate with a writable provider) | - | no Gap left | TODO |
| BP-4 | Typed response schemas for `/stats/*` (A-16), then regenerate `openapi.json` | A-16 | no generic objects in the contract | TODO |
| BP-5 | Decide ADR 0003: keep rules in application code, or move use cases into SQL functions (`fn_ingest_match`) | - | ADR merged | ASK |
| BP-6 | Rename env vars to implementation-neutral names (`DB_URL`...) with the old ones as aliases | - | compose and docs updated | TODO |
| BP-7 | Second reference implementation spike (FastAPI or .NET minimal) that passes the suite, to prove portability | BP-3 | suite green against it in CI | TODO |
| BP-8 | Frontend client generated from `spec/openapi.json` (no imports from backend code) | F-1 | | TODO |
| BP-9 | Run the suite against auth enabled (`API_TOKEN`) once login exists | L-2 | | TODO |

## 2. Phase 1 - Data migration (backend MVP)

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| P1-1 | Place the real `rocket_ia.db` in `legacy/data/`, profile it with `profile_sqlite.py`; paste output in an issue | - | list of JSON shapes, modes, outcomes, date formats, name variants | DONE (findings in docs/REAL-DATA-FINDINGS.md) |
| P1-2 | Adjust ETL parser to the real shapes found in P1-1 | P1-1 | `--dry-run` exits 0 or every mismatch explained | TODO |
| P1-3 | Resolve every row in `etl_issues.csv` (fix data or add rule) | P1-2 | issues file empty or each line accepted in writing | TODO |
| P1-4 | Decide ASK items Q1-Q6 and encode them (tie/streak rule, rosca definition, timezone, outcome meaning, "me") | P1-1 | decisions in `docs/DECISIONS.md` | ASK |
| P1-5 | Real migration run + backup of the SQLite file + pg_dump snapshot | P1-3,P1-4 | reconciliation shows all players match | TODO |
| P1-6 | Unit tests for ETL helpers (`parse_date`, `parse_player_entries`, `norm_side`) | - | pytest green in CI | TODO |
| P1-7 | Seed `game_modes` from real data (V2 migration if needed) | P1-1 | modes table matches real modes | TODO |

## 3. Phase 1 - REST API (contract first)

Contract = OpenAPI at `/v3/api-docs`. Every endpoint task: DTOs + controller + test + docs.
Existing: `POST/GET /matches`, `GET /matches/{id}`, `GET/POST /players`, `GET /stats/players`.

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| A-1 | Export `openapi.yaml` to `docs/api/` and add CI diff check (contract drift) | P0-5 | PR fails when contract changes unannounced | TODO |
| A-2 | Testcontainers integration test base class (Postgres 16) | P0-5 | one test boots context + Flyway | TODO |
| A-3 | `PUT /matches/{id}`, `DELETE /matches/{id}` | A-2 | tests incl. 404, stats recompute | TODO |
| A-4 | `GET /players/{id}` profile + per-match history (paged) | A-2 | | TODO |
| A-5 | `PUT /players/{id}` (rename, deactivate) with merge-duplicate-player helper | A-2 | merge moves all stats, no data loss | TODO |
| A-6 | Teams endpoints: list, detail, `GET /stats/teams` (replaces historical_teams_*) | A-2 | numbers equal legacy table after migration | TODO |
| A-7 | Championships endpoints: list, create (with roster), delete | A-2 | | TODO |
| A-8 | Stats filters: by mode, championship-only, last N sessions, `GET /stats/players/{id}/head-to-head` | A-2 | | TODO |
| A-9 | Session view: `GET /sessions` (matches grouped by `played_on`) + session summary | A-2 | Thursday night recap in one call | TODO |
| A-10 | Custom "assumption" metrics: extension point `MetricDefinition` (SQL view + name + description) exposed via `GET /stats/metrics` | A-2,Q7 | add a metric without touching controllers | ASK |
| A-11 | Error model: RFC 7807 everywhere, validation errors list fields | A-2 | | TODO |
| A-12 | Image upload `POST /matches/{id}/image` (local dir, size/type limits) | A-2 | file stored under `APP_UPLOAD_DIR`, URL saved | TODO |
| A-18 | Ingest rules for finals: at most one final per session date (warn), edit a final re-evaluates the champion; crowning edge cases | A-2 | | TODO |
| A-14 | Team merge + rename helper: merge two teams (legacy name variants) re-pointing matches/championships, and keep names as history | A-2 | no match loses its team; audit rows written | TODO |
| A-15 | `GET /audit?table=&rowPk=` change history endpoint (ADMIN) | A-2 | | TODO |
| A-16 | Capture `blue_led / orange_led / went_overtime` in match create and edit; typed DTOs for `/stats/*/periods` (currently generic maps) | A-2 | OpenAPI shows real schema | TODO |
| A-17 | Weekly championship definition check with real data (see Q12) | P1-5 | streaks match what the group remembers | ASK |
| AS-1 | Asset upload size/type hardening, orphan asset cleanup job | A-2 | | TODO |
| AS-2 | Drive helper: convert a Drive share link to a direct-download link before `URL -> LOCAL` migration | A-2 | | TODO |
| AS-3 | Implement `S3AssetStorage` (AWS SDK v2, works with MinIO/R2), then flip `writable()` | A-2 | upload + migrate LOCAL -> S3 tested with MinIO in compose | TODO |
| A-13 | Actuator health + readiness for compose and future Pi/cloud | P0-4 | `/actuator/health` used by compose | TODO |

## 4. Phase 2 - Web dashboards (starts after A-1 so types can be generated)

| ID | Task | Deps | Status |
|---|---|---|---|
| F-1 | `frontend/` scaffold (React + TS + Vite), generate API client from OpenAPI | A-1 | TODO |
| F-2 | Leaderboard page (all-time / year / range) | F-1 | TODO |
| F-3 | Player profile page (trends, streaks) | F-1,A-4 | TODO |
| F-4 | Quick-entry form (roster preload, auto winner, auto rosca w/ override) | F-1 | TODO |
| F-5 | Match feed with notes and image (review mode) | F-1,A-12 | TODO |
| F-6 | Team and championship pages | F-1,A-6,A-7 | TODO |
| F-8 | Crowning dialog after saving a final: ask name / logo / scene only for what `needs*` says | F-4,A-12 | TODO |
| F-7 | Nginx container + compose service | F-2 | TODO |

## 5. Phase 3 - Screenshot capture

| ID | Task | Deps | Status |
|---|---|---|---|
| C-1 | `POST /uploads/pending`, list, discard (table already exists) | A-12 | TODO |
| C-2 | `ScoreboardExtractor` interface + fake implementation for tests | C-1 | TODO |
| C-3 | First real extractor (vision LLM or local OCR) - choose via Q8 | C-2 | ASK |
| C-4 | Side-by-side verify/approve UI -> `MatchIngestionPort` | C-1,F-1 | TODO |
| C-5 | Extraction accuracy test set (20 real screenshots with expected JSON) | C-2 | TODO |

## 6. Phase 4 - Later (ports only; no work until needed)

| ID | Task | Deps | Status |
|---|---|---|---|
| L-6 | (version 10) Replay-file stats: `match_player_replay_stats` side table + replay adapter via the ingestion port. Not needed before | L-1 | LATER |
| L-8 | Load the fixed Rocket League bot names into `known_bot_names` once the list is available (seed migration) | Q17 | ASK |
| L-7 | Bot handling in capture: mark bots in the entry form and in screenshot extraction (bots show a name but no platform) | F-4,C-2 | TODO |


| ID | Task | Deps | Status |
|---|---|---|---|
| L-1 | `ExternalReplaySource` port + `POST /ports/external-replay` stub (BakkesMod / Ballchasing) | A-2 | TODO |
| L-2 | Auth: JWT login, user admin, enforce roles (`user_roles` exists) | A-2 | TODO |
| L-3 | Backups: restore drill documented and tested; off-machine copy | P0-4 | TODO |
| L-4 | Raspberry Pi / cloud deployment guide (multi-arch images, `buildx`) | P0-4 | TODO |
| L-5 | Mobile client spike against OpenAPI | A-1 | TODO |

## 7. Decisions needed from you

| # | Question | Default used now |
|---|---|---|
| Q1 | Does a draw break a win/loss streak? | Yes (draw breaks both) |
| Q2 | ANSWERED: rosca = team finished with 0 goals; super rosca = all stats 0 for everyone on the team. Both tracked for the team and for each player on it, never from one player's own zeros (BR-METRICS-2, 2b) | derived in views |
| Q3 | Timezone / meaning of dates in legacy rows (date only or datetime?) | session date only |
| Q4 | What does legacy `matches.outcome` mean and whose perspective ("myStats" = whose)? | ignored; `--me` flag |
| Q5 | Are teams fixed named squads with stable rosters, or ad-hoc names each week? | ad-hoc; rosters derived |
| Q6 | Should championship matches count in normal leaderboards? | yes |
| Q7 | Which "assumption" metrics exist today (send formulas / the sheet columns)? | none implemented beyond roscas/own goals |
| Q8 | Screenshot reading: paid vision LLM API vs fully local OCR (privacy/cost)? | undecided |
| Q9 | Who are the contributors and who owns which area (for CODEOWNERS)? | all `@Dark3nz0` |
| Q10 | Is `rocket_ia.db` safe to commit to a private repo, or keep it out of git (current: ignored, lives in `legacy/data/`)? | ignored |
| Q16 | Business rules in application code (today) or in the database as functions (BP-5)? Decide before a second implementation | application code |
| Q17 | ANSWERED: bots are hidden from dashboards by default; they have fixed names (no prefix). Pending: the list of names (user to provide; none found online). Registry exists (`known_bot_names`, `POST /api/v1/admin/bots`, ETL `--bot-names-file`) | excluded |
| Q15 | Does the legacy `isChampionship` flag mean "la final final"? Do legacy finals missing from `championships` need rows created? | yes; reported as `FINAL_WITHOUT_CHAMPIONSHIP` |
| Q12 | What exactly is a championship week: one row in `championships` per week, played as one or several flagged matches? Do absent weeks break a streak? | one row per week; absent weeks skipped |
| Q13 | How is "led at some point" captured: ask on the entry form (checkbox), read from screenshot, or later from replay data? | form checkbox |
| Q14 | Week starts Monday (ISO). OK, and are quarters calendar quarters? | yes / yes |
| Q11 | Backup target: iCloud/Drive folder, NAS, or cloud bucket? | local `./backups` |
| Q18 | ANSWERED: legacy team names that are only a lineup ("Rafa Marino Hugo") are treated as unnamed teams, identified by roster | importer `is_lineup_label`; 593 team sides are roster-identified |
| Q19 | Define the ambiguous records: Si si ya te vimos (fewest wins in a session? minimum matches?), Caliente (streak or per session?), Cruz Azul and Tournament Champion (what counts as a runner-up / a tournament?) | records marked NEEDS_DEFINITION |
| Q21 | The SQL Server backup has about 285 player-match rows SQLite lacks (no match numbers, no shots or score) plus the session of 2026-12-03. Import them as lightweight matches, import only the missing session, or keep SQLite as the base? | see REAL-DATA-FINDINGS |
| Q22 | 44 logo files belong to teams unknown to the matches (Ramones, Los Guzman, Mujerzuelas...) or spelled differently (ChivaAlada, Microbuseeros, Vendpatrias del America...). Create the missing teams with their logos, and which spellings map to which team? | `--create-missing` |
| Q23 | The sheet lists former names (Therians = Apaticos Decidiosos, Bombarderos Capibaras = Chimeneas, Clamidia = Capibaras Hechizados, Pitolisos = Thunderdragons, Mal de Ojo = Lenguas de Seda, La Chiva Alada = Alegria). Give the dates of each rename to load them as name history | team_names periods |
| Q20 | Todo terreno: total goals of both teams in a 4v4, or one team's goals? | record rule BR-RECORDS-4 assumes total |

### Skills, logos and records tasks
| ID | Task | Status |
|---|---|---|
| SK-1 | Skills, ratings, player logos and records in the schema, API and conformance suite | DONE |
| SK-2 | Load the skill grades and the old record sheet with `migration/seed_profile_data.py` | DONE |
| SK-3 | Radar chart and player card in the web UI | TODO (after F-1) |
| SK-4 | Capture match duration to derive "Que siga la fiesta" | TODO |
| SRC-1 | Restore and analyse the SQL Server backup; save its stored procedures under `legacy/sql` | DONE |
| SRC-2 | Import team logos from the Drive folder (`import_team_logos.py`) | DONE (44 files pending Q22) |
| SRC-3 | Reconcile the SQL Server player rows with SQLite and import the missing session | TODO (Q21) |
| SRC-4 | Port the useful stored procedures to API endpoints or views (streak by player, totals by year, duels, comparisons) | TODO |
| SK-5 | Apply the session-day rule (BR-SESSION-1) in screenshot and replay capture | TODO |

## 8. Suggested order for the first sprint
1. You: P1-1 (profile real DB), answer Q1-Q6.
2. Parallel: P0-4 (compose smoke test), P0-5 (CI), P1-6 (ETL unit tests), A-2 (test base).
3. Then P1-2 -> P1-3 -> P1-5.
4. After A-1 lands, frontend work can fork off independently.
