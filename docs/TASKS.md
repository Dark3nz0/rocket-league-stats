# Task Plan (for review)

Rules: one task = one PR, ideally under a day. `Deps` lists task IDs that must be merged first.
Tasks in the same phase with no shared deps can run in parallel. "AC" = acceptance criteria.
Status legend: DONE = already in the repo (scaffold PR), TODO = open, ASK = blocked on a decision in section 7.

## 1. Phase 0 - Repo foundation

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| P0-1 | Folder structure, compose, env template, gitignore | - | `docker compose config` valid | DONE |
| P0-2 | V1 normalized schema | - | applies clean on PG16; views queryable | DONE |
| P0-3 | Spring skeleton: entities, repos, ingestion port, controllers, stats query | P0-2 | `mvn package` passes; app boots, Flyway + Hibernate validate OK | DONE |
| P0-4 | Run `docker compose up` on a Mac and fix whatever breaks (healthcheck, backend startup order, ports) | P0-1,3 | stack up from clean clone using README only | DONE (Colima; the suite now has 203 scenarios) |
| P0-5 | CI: conformance workflow on PR (build, API up, OpenAPI check, behave) | P0-3 | required check on `main` | DONE for conformance; `mvn verify` and Python lint TODO |
| P0-6 | Branch protection + CODEOWNERS review per folder | - | rules active | DONE (rulesets `pull-request-rule` and `require-conformance`; CODEOWNERS all `@Dark3nz0`) |
| P0-7 | CI check of commit messages and PR title (commitlint or a small script): `type: Subject`, 50-character subject, no trailing period | P0-5 | bad message fails the check | TODO |

## 1b. Blueprint and portability (see [BLUEPRINT.md](BLUEPRINT.md))

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| BP-1 | Shared migrations folder, OpenAPI export + drift check, conformance suite (now 228 scenarios), CI workflow | - | suite green locally on the reference implementation | DONE |
| BP-2 | `.github/workflows/conformance.yml` as a required check | P0-6 | red when a scenario or the contract breaks | DONE (ruleset `require-conformance`) |
| BP-3 | Close the "Gap" lines in BLUEPRINT.md with scenarios (pagination, ingestion source, asset migrate with a writable provider). One final per date is done | - | no Gap left | PARTIAL |
| BP-4 | Typed response schemas for `/stats/*` (A-16), then regenerate `openapi.json` | A-16 | no generic objects in the contract | TODO |
| BP-5 | ADR 0003: no stored procedures or functions in the database; views plus application code (see `docs/adr/0003-no-logic-in-the-database.md`) | - | ADR merged | DONE |
| BP-6 | Rename env vars to implementation-neutral names (`DB_URL`...) with the old ones as aliases | - | compose and docs updated | TODO |
| BP-7 | Second reference implementation spike (FastAPI or .NET minimal) that passes the suite, to prove portability | BP-3 | suite green against it in CI | TODO |
| BP-8 | Frontend client generated from `spec/openapi.json` (no imports from backend code) | F-1 | | TODO |
| BP-9 | Run the suite against auth enabled (`API_TOKEN`) once login exists | L-2 | | DONE: all 228 scenarios pass with auth on (`auth.feature` checks the roles); CI runs the suite with auth off and on and `APP_ADMIN_TOKEN` |
| BP-10 | Conformance against a throwaway stack: `docker-compose.test.yml` (in-memory database, port 18080) and `conformance/run_isolated.sh`, so local runs stop writing test rows into the real database | BP-1 | live database unchanged after a full run | DONE |

## 2. Phase 1 - Data migration (backend MVP)

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| P1-1 | Place the real `rocket_ia.db` in `legacy/data/`, profile it with `profile_sqlite.py`; paste output in an issue | - | list of JSON shapes, modes, outcomes, date formats, name variants | DONE (findings in docs/REAL-DATA-FINDINGS.md) |
| P1-2 | Adjust ETL parser to the real shapes found in P1-1 | P1-1 | `--dry-run` exits 0 or every mismatch explained | DONE (real shapes, session-day rule, exit 2 only for reconciliation differences) |
| P1-3 | Resolve every row in `etl_issues.csv` (fix data or add rule) | P1-2 | issues file empty or each line accepted in writing | PARTLY: 254 issues explained in docs/REAL-DATA-FINDINGS.md; some need your decision (below) |
| P1-4 | Decide ASK items Q1-Q6 and encode them (tie/streak rule, rosca definition, timezone, outcome meaning, "me") | P1-1 | decisions recorded here (section 7) and in BLUEPRINT | PARTLY: Q2, Q3 (BR-SESSION-1), Q15, Q18 answered; Q1, Q4-Q6 keep their defaults |
| P1-5 | Real migration run + backup of the SQLite file + pg_dump snapshot | P1-3,P1-4 | reconciliation shows all players match | DONE (`migration/load_all.sh`); pg_dump snapshot TODO |
| P1-6 | Unit tests for ETL helpers (`parse_date`, `parse_player_entries`, `norm_side`) | - | pytest green in CI | TODO |
| P1-7 | Seed `game_modes` from real data | P1-1 | modes table matches real modes | DONE: V1 seeds UNKNOWN, 2V2, 3V3, 4V4 |

## 3. Phase 1 - REST API (contract first)

Contract = OpenAPI at `/v3/api-docs`. Every endpoint task: DTOs + controller + test + docs.
Existing: matches, players, teams (names, logos, members, logo gaps), stats and periods, finals, bots, assets, skills, player logos, records and side tournaments (see SYSTEM-OVERVIEW section 6).

| ID | Task | Deps | AC | Status |
|---|---|---|---|---|
| A-1 | `spec/openapi.json` export and drift check (`spec/tools/openapi.py` export and check), run by the conformance workflow on every PR | P0-5 | PR fails when the contract changes unannounced | DONE |
| A-2 | Testcontainers integration tests | - | replaced by the conformance suite, which runs the real API against a real Postgres in CI | CLOSED (replaced) |
| A-3 | `PUT /matches/{id}` replaces a match (fix typos, players included; a final is crowned again), `DELETE` is a soft delete (`deleted_at`, V10), `POST /matches/{id}/restore` undoes it | A-2 | `matches_edit.feature`; deleted matches leave every list and statistic | DONE |
| A-4 | `GET /players/{id}` profile (aliases, match count, first and last night) and `GET /players/{id}/matches` paged history | A-2 | `players_edit.feature` | DONE |
| A-5 | `PUT /players/{id}` (rename, deactivate), aliases (`player_aliases`, V11) and `POST /players/{id}/merge` | A-2 | merge moves stats, championships, logos, ratings, placements; the old name stays as an alias and resolves in new matches | DONE |
| A-6 | Teams endpoints: list, names, logos, members, `GET /stats/teams` with the leaderboard filters | A-2 | covered by teams_history and stats_filters features | DONE |
| A-7 | `GET /championships` list with roster (from/to/year, limit). Creating or deleting by hand is not offered: a final creates the champion, editing or deleting the final fixes it | A-2 | `championships.feature` | DONE |
| A-8 | Leaderboard filters on `/stats/players` and `/stats/teams`: `mode` (2V2, 3V3, 4V4), `finalsOnly`, `side` (team colour), `quarter` (1-4), `lastSessions` (N) besides from/to/year | A-2 | `stats_filters.feature` | DONE |
| A-9 | Session view: `GET /sessions` and `GET /sessions/{date}` (summary, players, teams, champion, best and worst of the night) | A-2 | `sessions.feature` | DONE |
| A-10 | Custom "assumption" metrics: extension point `MetricDefinition` (SQL view + name + description) exposed via `GET /stats/metrics` | A-2,Q7 | add a metric without touching controllers | ASK |
| A-11 | Error model: every error is RFC 9457 `application/problem+json` (type, title, status, detail, instance); validation failures add `errors: [{field, message}]`; unexpected errors are a generic 500 with the detail only in the log | A-2 | conformance step `the response is a problem document` on every error scenario | DONE |
| A-12 | `POST /matches/screenshot` stores a screenshot (mode STORE_ONLY, or READ_AND_STORE to also get a draft), `POST /matches/{id}/image` attaches one to a match. Limits and provider are configuration | A-2 | `screenshots.feature`, `assets.feature` | DONE |
| A-18 | Finals: one final per session date (409, also when editing or restoring); sessions may have none; editing or deleting a final re-evaluates the champion | A-2 | `finals.feature`, `matches_edit.feature` | DONE |
| A-19 | Estimated dates: `datesEstimated` in names and logos, `PUT` to replace their dates, `GET /estimated-dates` worklist | A-2 | `teams_history.feature` | DONE |
| A-14 | Team merge endpoint | A-2 | not needed: every duplicate found while loading the data was merged by `migration/merge_teams.py` (DQ-1); the unnamed roster variants are intentional | CLOSED |
| A-15 | `GET /api/v1/admin/audit` change history (filters table, rowPk, changedBy, limit; ADMIN when auth is on), covered by `audit.feature` | A-2 | | DONE |
| A-16 | `blue_led / orange_led / went_overtime` on match create and edit: DONE. Typed DTOs for `/stats/*/periods` and the team leaderboard (currently generic maps) | A-2 | OpenAPI shows real schema | PARTIAL |
| A-17 | Weekly championship definition check with real data (see Q12) | P1-5 | streaks match what the group remembers | ASK |
| AS-1 | Upload limits (`app.assets.max-size-bytes`, `allowed-types`, file signature check) and orphan assets: `GET /admin/assets/orphans` reports, `DELETE ...?confirm=true` removes (older than 24 h) | A-2 | `assets.feature`, `screenshots.feature` | DONE |
| AS-2 | Google Drive share links are stored as direct links (`DriveLinks`) | A-2 | `assets.feature` | DONE |
| AS-3 | Implement `S3AssetStorage` (AWS SDK v2, works with MinIO/R2), then flip `writable()` | A-2 | upload + migrate LOCAL -> S3 tested with MinIO in compose | TODO |
| AS-4 | Google Drive storage provider for files (screenshots and logos), a new `AssetStorage` class plus a `GDRIVE` row in `storage_providers`; migrate with `AssetMigrationService`. Images stay out of the DB (only `assets` rows) | AS-3 | upload + migrate LOCAL -> GDRIVE tested | TODO (not started, decided 2026-12-09) |
| A-13 | Actuator health + readiness for compose and future Pi/cloud | P0-4 | `/actuator/health` used by compose | DONE: actuator with health only (liveness, readiness incl. database), compose backend healthcheck, bot waits for a healthy backend, `session.sh doctor` checks readiness, `health.feature` (BR-HEALTH-1) |

## 3b. Security backlog (review of the app-audit change; not a priority: about 8 trusted users on a LAN)
| ID | Finding | Severity | Plan | Status |
|---|---|---|---|---|
| SEC-1 | `app.auth.enabled=false` is still the default in the code and `.env.example`; with it on (as in the local `.env` and CI) tokens and roles protect every endpoint (VIEWER, CAPTURER, EDITOR, ADMIN), but swagger and `/v3/api-docs` stay open | Medium (LAN only) | keep auth on for any real run; make it the default; JWT login (L-2) | PARTLY DONE: tokens and roles exist, default still off |
| SEC-2 | `X-Actor` header is client supplied, so `audit_log.changed_by` can be forged | Low | when auth is on, take the actor from the authenticated user and ignore the header | TODO |
| SEC-3 | `changed_from` (IP, X-Forwarded-For, user agent) is recorded unverified; behind a proxy the IP is the proxy's and XFF is spoofable | Low | configure trusted proxy (`server.forward-headers-strategy`) when a reverse proxy is added | TODO |
| SEC-4 | `/swagger-ui`, `/v3/api-docs` and write endpoints are open when auth is off; CSRF is disabled (fine for header/basic auth, revisit if cookies are ever used) | Low | restrict docs in prod profile | TODO |
| SEC-5 | External asset URLs are stored as given (`registerExternalUrl`); safe while the backend never fetches them | Low | if a fetch/copy feature is added (AssetMigrationService, A-12), allow only http(s) hosts on a list, block private ranges, validate type/size | TODO |
| SEC-6 | `audit_log` has no retention and no retention rule (read endpoint exists, A-15) | Low | add a retention rule | TODO |
| SEC-7 | Python ETL writes are not audited (they bypass the app) | Low | log run id and counts to `audit_log` at the end of each load, or accept | TODO |
| SEC-8 | The backend and bot containers run as root (`backend/Dockerfile`, `bot/Dockerfile` have no `USER`); on a LAN-only setup the exposure is small, but a compromised container would have root inside it | Low | add a non-root `USER` to both images; check the upload folder (`match_uploads` volume) and the bot data volume (`bot_data`) stay writable, then rebuild and run `scripts/session.sh doctor` | TODO (after Thursday) |

Trail added now: every non-GET request (and any error) is logged on logger `access` with method, path, status, actor, client IP, forwarded IP and user agent; the same origin is stored in `audit_log.changed_from` (V9).

## 4. Phase 2 - Web dashboards (A-1 is done, so the client can be generated from `spec/openapi.json`)

| ID | Task | Deps | Status |
|---|---|---|---|
| F-1 | `frontend/` scaffold (React + TS + Vite), generate API client from OpenAPI | A-1 | DONE (`frontend/`, `npm run gen:types` for the typed endpoints; stats types by hand until BP-4) |
| F-2 | Leaderboard page (all-time / year / range) | F-1 | DONE (year, mode, last nights, finals only) |
| F-3 | Player profile page (trends, streaks) | F-1,A-4 | DONE first version (stats, rolling win rate, recent matches); streaks are on their own page |
| F-4 | Quick-entry form (roster preload, auto winner, auto rosca w/ override): the Capture area of the web app, same screen as C-7 (ADR 0004) | F-1 | TODO |
| F-5 | Match feed with notes and image (review mode) | F-1,A-12 | TODO |
| F-6 | Team and championship pages | F-1,A-6,A-7 | PARTLY DONE: team standings and trophy shelf; name history and logo gallery are not built |
| F-8 | Crowning dialog after saving a final: ask name / logo / scene only for what `needs*` says | F-4,A-12 | TODO |
| F-12 | Boards page (`/boards`): night summary, this night vs last (green/red cards), all-time table, laid out like the old desktop screens, with a Download PNG button; `?board=compare` or `alltime` opens one | F-1 | DONE |
| F-13 | Awards board (best player, best partner of the best player, third who shone, worst player, player dragged by the worst, third who did nothing): `GET /sessions/{date}/awards` (BR-SESSION-4) and the Night awards board; Sofi, Rodri, Fabri and Rafa are left off every board | F-12 | DONE |
| F-14 | Boards as images without the browser: headless Chrome renders `/boards?board=...` to PNG; bot command to post it in the channel | F-12 | TODO |
| F-7 | Nginx container + compose service (`web` profile, `WEB_PORT`) | F-2 | DONE |
| F-10 | Dashboards v1 in `frontend/`: night recap, leaderboard, streaks, trends and week over week, players head to head, team standings, finals and trophies, records, player profile, bots. Plain SVG charts. Checked against the live API with screenshots | F-1 | `npm run build` clean; each page rendered against the live backend | DONE |
| F-11 | Dashboards still to build: team head to head and team profile, season and quarter reports, most dramatic match, rivalry of the month, capture health and OCR quality (admin), installable PWA | F-10 | | PENDING |

## 5. Phase 3 - Screenshot capture

| ID | Task | Deps | Status |
|---|---|---|---|
| C-1 | Persistent drafts: every screenshot is a draft; list, get, correct, confirm, discard; `externalRef` dedupe; `source` DISCORD / MOBILE_APP; `requestedBy` from `X-Actor` (V13, BR-DRAFTS, 7 scenarios) | A-12 | DONE |
| C-2 | Reader as a configurable strategy (`ReaderChain`, `app.screenshots.reader` ordered list, failing engine skipped) and `CLAUDE_VISION` engine; no vendor is required | C-1 | DONE (untested against the real API: needs a key and real screenshots, see C-5) |
| C-3 | Claude vision reader on real screenshots. Key in the root `.env`: `ANTHROPIC_API_KEY`, `APP_SCREENSHOT_MODE=READ_AND_STORE`, `APP_SCREENSHOT_READER=CLAUDE_VISION,NONE`, then `scripts/session.sh restart`. Try photos with `scripts/ocr_trial.sh photo.jpg ...` (discards its drafts). Trial 2026-12-09 on 5 phone photos of the TV (Spanish UI, tilted): every row, score, mode and MVP read correctly after two fixes (the reply starts with a thinking block that the reader ignored, and the prompt now lists AI bot rows and strips clan tags). Cost about $0.013 per photo. Open: the same player is spelled differently across photos (`ENZØ_MTRX` / `ENZ0_MTRX`, `v1cth0r03` for Vict0r03), so names need aliases or fuzzy matching on ingestion; only 5 photos tried, no accuracy set yet (C-5) | C-2,C-5 | DONE for the 5-photo trial; the full accuracy set is C-5 |
| C-6 | Discord bot (separate small service using `spec/openapi.json`): screenshot in a channel -> `POST /matches/screenshot?source=DISCORD&externalRef=discord:<message id>` with `X-Actor: discord:<user id>` -> draft reply with confirm / edit / discard buttons -> `PUT` and `/confirm`; unknown player names resolved with an alias | C-1,C-2 | DONE v1 (`bot/`, Python `discord.py`; `!logo` / `!escena` still to do) |
| C-7 | Capture area of the web app (responsive, phone first, installable as a PWA; ADR 0004, replaces the separate "mobile page"): start a night from the roster, tap scores, "same players as last match", upload the screenshot, confirm drafts; same draft endpoints as the bot; players come and go during the night (see C-10) | C-1,F-1 | TODO |
| C-10 | Roster changes during a night: players arrive late or leave early, so the Capture area keeps a "here now" list that is one tap per player (arrive / leave, add a guest or sub), pre-fills each match from it and from the last match, and lets a match's players be swapped before confirming. Matches already carry their own player list, so no schema change is needed to start; an optional server-side attendance list per night (`/sessions/{date}/attendance`, so the bot and the app share it) is the next step | C-7 | TODO |
| C-11 | Capture a match before its photo: create an empty draft, attach the image later (`POST /matches/drafts/{id}/image`), accept partial updates. Command list: [discord-bot/COMMANDS.md](discord-bot/COMMANDS.md) | C-1 | DONE (V14, `POST/PATCH /matches/drafts`, `POST /matches/drafts/{id}/image`) |
| C-12 | `GET /teams/resolve?players=...`: which team (and name) a roster is | A-1 | DONE |
| C-13 | `GET /stats/matchup?blue=...&orange=...`: record, win chance, rosca / super rosca / mazapan chances, blue and orange counts, streaks, form (the `!previa` command) | C-12 | DONE (also `GET /stats/teams/{id}/profile`; bounds `date`, `from`, `to`, `finalsOnly`) |
| L-8 | Future: Rocket League Stats API bridge (PC-side program on TCP 49123: last `UpdateState` plus `GoalScored` / `StatfeedEvent` on `MatchEnded` become one `POST /matches`; needs ingestion source `STATS_API`, an extras table and a lookup by platform id). Findings and field mapping: [integrations/ROCKET-LEAGUE-STATS-API.md](integrations/ROCKET-LEAGUE-STATS-API.md) | C-11 | LATER |
| C-15 | Bot texts in language catalogs (`bot/rlbot/i18n.py`: Spanish default, English with `BOT_LANG=en`, English command aliases), `!ayuda` as a described table, `!equipos`, `!mz` inferred from the score, `!ver` with MVP, rosca, super rosca and mazapan | C-6 | DONE |
| OPS-1 | `scripts/session.sh`: start, stop, restart, status, logs, doctor, update, backup, rebuild, reset-bot, open, autostart (documented in CONTRIBUTING-SETUP) | C-6 | DONE |
| QA-1 | Bug hunt on the bot, REST API and runbook scripts: 400 instead of 500 for bad input, draft confirm locks the row, duplicate players across sides refused, bot never goes silent, replies split under 2000 characters, regression guards (`bug_hunt.feature`, `bot/tests/test_bugs.py`, `test_guards.py`, `scripts/tests/run.sh`) | C-6, OPS-1 | DONE |
| QA-2 | Follow-ups of the bug hunt: `/teams/resolve?players=` splits on commas only, dates limited to years 1900 to 2100, V17 makes `external_match_id` unique among active matches (restore of a clashing match is 409), bot attendance ignores case and alias duplicates, scripts read `.env` with a safe dotenv parser (`scripts/lib/env.sh`) and `doctor` lints it | QA-1 | DONE |
| C-14 | Roles for the bot: `APP_READONLY_TOKEN` (VIEWER, people outside the whitelist), `APP_SERVICE_TOKEN` (EDITOR, whitelist), optional `APP_CAPTURE_TOKEN` (CAPTURER: adds matches through drafts, screenshots or `POST /matches`, cannot edit or delete saved data); V15 adds the CAPTURER role. Checked with auth on in the throwaway stack | C-8 | DONE |
| C-8 | Bot credential: a shared service token (`APP_SERVICE_TOKEN`, sent as `Authorization: Bearer <token>`) lets the bot and the web app in as EDITOR when `APP_AUTH_ENABLED=true`; never ADMIN. `ServiceTokenFilter`, checked on the throwaway stack (no token 401, wrong 401, right 200, `/admin` still refused) | SEC-1 | DONE |
| C-9 | Drafts housekeeping: expire old PENDING drafts and delete their images (orphan cleanup already lists unreferenced assets) | C-1 | TODO |
| C-4 | Side-by-side verify/approve UI -> `MatchIngestionPort` | C-1,F-1 | TODO |
| C-5 | Extraction accuracy test set (20 real screenshots with expected JSON) | C-2 | TODO |
| C-16 | EXPERIMENT: local Python OCR reader in `ocr-py/` (PaddleOCR behind an `OcrEngine` strategy; RapidOCR and EasyOCR also implemented), tuned on `legacy/data/final.csv` (277 photos, 184 dev / 93 holdout) in 10 rounds. Holdout cells: PaddleOCR 99.0% (94% of photos fully correct), RapidOCR 96.1%, EasyOCR about 66% (3x upscale, sample); Claude vision 99.8% on 18 photos. The six suspected typos listed below were checked by the owner and fixed in final.csv | C-3, C-5 | `PythonOcrReader` is wired (C-21); re-measure after the next labeled batch. Suspected typos in final.csv (check the photos): match_1786687990314_4g88q ENZ0_MTRX points 165 vs 185; match_1786691676636_o6rgv ENZ0_MTRX saves 0 vs 1; match_1787294867803_aqrwn i0zzEnrike points 184 vs 194; match_1787894677487_zq413 hupercast saves 0 vs 1; match_1790923850596_k3qlz littlepupet82 saves/shots swapped (confirmed); match_1791525566122_vnzd0 daviduami saves 0 vs 1 | EXPERIMENT |
| C-17 | OCR: cells the main engine never saw are filled from another engine's reading (`ocr_engine/ensemble.py` `fill_unread`, `--fallback` in the CLI); a cell the main engine read is never overridden | C-16 | holdout: PaddleOCR + RapidOCR fill 87/93 photos fully correct vs 86 alone; cells 99.0% both (small gain) | DONE |
| C-18 | OCR improvement, to decide in its own PR: low-confidence rows or photos (per-row `certainty`, unread cells, goals not adding up to the score) go to a person or to the Claude vision reader as fallback; pay only for the roughly 5% of photos that need it | C-16, C-3 | accuracy and cost of the mixed reader on the labeled set | PENDING (decision) |
| C-19 | OCR: recogniser trained on the labeled cells of `final.csv` (6460 train crops, 3275 held-out). PaddleOCR's own recogniser could not be fine-tuned on this Mac (CPU training about 1 sample/s, 16 h per run), so a small digit model (CRNN + CTC, PyTorch, exported to `ocr-py/models/digits.onnx`, 1.8 MB) is used as a second opinion on every cell (`ocr_engine/digits.py`) | C-16 | held-out crops: digit model 99.6% exact vs stock PaddleOCR recogniser 80.5%; holdout photos: RapidOCR cells 92.5% -> 96.8% (18 -> 59 fully correct), PaddleOCR 99.0% (86 -> 88 fully correct) | DONE |
| C-20 | OCR improvement, to decide: fine-tune the PaddleOCR recogniser itself on a GPU machine with `ocr-py/finetune/run.sh` (config and dataset builder are ready), then compare with the digit model | C-19 | held-out crops and photos vs the digit model | BACK BURNER (no GPU available) |
| C-21 | `PYTHON_OCR` reader: backend `PythonOcrReader` calls the `ocr` service (`docker compose --profile ocr`), which runs engine, parser, digit-model verification and review flags. Docker image uses the `paddle_onnx` engine (Paddle models exported to ONNX, onnxruntime only) because Paddle segfaults on Linux arm64. Homography correction tested and rejected | C-16, C-19 | holdout 93 photos: 98.5% cells, 84 fully right (90%); 82 photos carry no review flag and 93.9% of those are right, 4 of 9 wrong photos are flagged. Native PaddleOCR 99.0% cells, 86 fully right | DONE |
| C-22 | Multi-input drafts, phase 1: `draft_evidence` (V18, append-only, one row per distinct image, kind ROSTER or SCOREBOARD), typed layer `manual_payload`, merge by canonical name in `DraftMerge` (typed > final scoreboard > roster), `evidence[]` and `conflicts[]` on `GET /matches/drafts/{id}`, sha256 dedupe per draft. Covers capture scenarios A to D | C-1 | `DraftMergeTest` (8), 5 conformance scenarios, suite 215/215 | DONE |
| C-23 | Multi-input drafts, phase 2: `GET/POST /matches/drafts/open` and `/open/image` (kind AUTO), bot keeps no draft id, sends only what changed, shows conflicts; player guide `docs/CAPTURE-GUIDE.md` | C-22 | 5 conformance scenarios (suite 220/220), bot tests 55 | DONE |
| C-24 | Multi-input drafts, phase 3: `version` + `If-Match` on drafts, same flow in the web and mobile apps, dedupe by image across drafts; measuring the OCR reader on real start (all-zero) screenshots is deprioritized: there are few start screenshots (scenarios A and D work but are unmeasured, B and C are the day-to-day flows) | C-23 | | PENDING |
| C-25 | Bot refinements: `!foto` / `!foto inicio` / `!foto quitar`, `!fotos`, `!azul +Hugo -Pp`, reply after a photo shows the merged match and differences, `!ok` says where the data came from, new help text; backend `DELETE /matches/drafts/{id}/evidence/{eid}`, `evidence[].id`, `sources[]` (BR-DRAFT-8) | C-23 | bot tests 64, conformance 224 | DONE |
| C-26 | Bug hunt of the capture work, items 1 to 5 fixed: several bots with one name (merge, PATCH diff, `set_side`), OCR no longer runs inside a transaction or the open-draft lock, open draft of another day is named (not orphaned; `!fecha` moves it, `!cancelar` and `!nuevo` find it), same image with another kind is relabelled, `!foto quitar` as a caption | C-25 | `DraftMergeTest` 10, bot tests 71, conformance 226 | DONE |
| C-28 | Dry run: `POST /matches/drafts/{id}/dry-run` (always rolled back), bot `!probar` and `BOT_DRY_RUN=true` (`!ok` never saves) | C-26 | | DONE |
| C-27 | Bug hunt, remaining low items: removing a typed field does not hide the screenshot's value (6); audit rows missing for drafts created through `/open` (7); `readerStatus` after a merge with typed players (8); OCR service input handling, timeouts and the lock held while replying (9); 12 MB vs 10 MB limits (10); bot nicknames hard-coded vs `player_aliases` (12) | C-26 | | PENDING |

## 6. Phase 4 - Later (ports only; no work until needed)

| ID | Task | Deps | Status |
|---|---|---|---|
| L-6 | (version 10) Replay-file stats: `match_player_replay_stats` side table + replay adapter via the ingestion port. Not needed before | L-1 | LATER |
| L-9 | Load the fixed Rocket League bot names into `known_bot_names` (seed migration `V2__seed_known_bot_names.sql`, 54 names + `Bot`) | Q17 | DONE |
| L-7 | Bot handling in capture: mark bots in the entry form and in screenshot extraction (bots show a name but no platform) | F-4,C-2 | bots flagged without typing | PARTLY DONE: Discord `!bot azul 1`; the Capture area form and the screenshot reader are TODO |


| ID | Task | Deps | Status |
|---|---|---|---|
| L-1 | `ExternalReplaySource` port + `POST /ports/external-replay` stub (BakkesMod / Ballchasing) | A-2 | TODO |
| L-2 | Auth: JWT login, user admin, enforce roles (`user_roles` exists) | A-2 | TODO |
| L-3 | Backups: restore drill documented and tested; off-machine copy | P0-4 | a dump restores into an empty database and the copy lives off this Mac | TODO: the daily sidecar and `scripts/session.sh backup` already write dumps; the restore drill and the off-machine copy are missing; the uploads volume (`rocket-league-stats_match_uploads`, screenshot files) is not in any backup until AS-3/AS-4 move files off the Mac or a volume archive is added |
| L-4 | Raspberry Pi / cloud deployment guide (multi-arch images, `buildx`) | P0-4 | TODO |
| L-5 | Native mobile app (far future) against the published OpenAPI contract; a spike first | A-1 | TODO (far future) |
| F-9 | Role-scoped areas in the one web app: Dashboards (VIEWER+), Capture (CAPTURER+), Admin (ADMIN); the role of the token decides what is shown, the API enforces it; a BFF only if login (L-2) or the native app needs one (ADR 0004) | F-1 | TODO |

## 7. Decisions needed from you

| # | Question | Default used now |
|---|---|---|
| Q1 | Does a draw break a win/loss streak? | Yes (draw breaks both) |
| Q2 | ANSWERED: rosca = team finished with 0 goals; super rosca = goals, assists, saves and shots all 0 for everyone on the team (points do not count, Q27). Both tracked for the team and for each player on it, never from one player's own zeros (BR-METRICS-2, 2b) | derived in views |
| Q3 | ANSWERED: a session is one Thursday night; the session day is the local (Mexico City) start time minus 6 hours (BR-SESSION-1) | `played_on` = session day |
| Q4 | What does legacy `matches.outcome` mean and whose perspective ("myStats" = whose)? | ignored; `--me` flag |
| Q5 | Are teams fixed named squads with stable rosters, or ad-hoc names each week? | ad-hoc; rosters derived |
| Q6 | Should championship matches count in normal leaderboards? | yes |
| Q7 | Which "assumption" metrics exist today (send formulas / the sheet columns)? | none implemented beyond roscas/own goals |
| Q8 | Screenshot reading: paid vision LLM API vs fully local OCR (privacy/cost)? | undecided |
| Q9 | Who are the contributors and who owns which area (for CODEOWNERS)? | all `@Dark3nz0` |
| Q10 | Is `rocket_ia.db` safe to commit to a private repo, or keep it out of git (current: ignored, lives in `legacy/data/`)? | ignored |
| Q16 | ANSWERED: business rules stay in application code; the database keeps tables and views only (ADR 0003) | ADR 0003 |
| Q17 | ANSWERED: bots are hidden from dashboards by default; they have fixed names (no prefix). The list of names was provided and is seeded by `V2__seed_known_bot_names.sql`. Registry exists (`known_bot_names`, `POST /api/v1/admin/bots`, ETL `--bot-names-file`) | excluded |
| Q15 | ANSWERED: yes, the flag means the final; titles come from the old table, the champions sheet (within 3 days) and the SQL Server backup, and finals without a title are crowned from the match | `apply_champion_sheet`; the 2025-10-30 and 2026-11-12 titles were decided by hand |
| Q12 | What exactly is a championship week: one row in `championships` per week, played as one or several flagged matches? Do absent weeks break a streak? | one row per week; absent weeks skipped |
| Q13 | How is "led at some point" captured: ask on the entry form (checkbox), read from screenshot, or later from replay data? | form checkbox |
| Q14 | Week starts Monday (ISO). OK, and are quarters calendar quarters? | yes / yes |
| Q11 | Backup target: iCloud/Drive folder, NAS, or cloud bucket? | local `./backups` |
| Q18 | ANSWERED: legacy team names that are only a lineup ("Rafa Marino Hugo") are treated as unnamed teams, identified by roster | importer `is_lineup_label`; 593 team sides are roster-identified |
| Q19 | ANSWERED: Si si ya te vimos = fewest wins (min. 1) in one night, to the player (any team), ties share it; Caliente = older name of Señor de las roscas (`record_aliases`); Cruz Azul / Tournament Champion = 2nd / 1st places in side tournaments, counted from `tournament_placements` | `V3__tournament_placements_and_records.sql`, BR-RECORDS-5 |
| Q21 | ANSWERED: fill the gaps from the SQL Server backup as lightweight matches (source LEGACY_SQLSERVER: sides by order, points and shots 0) and import the missing session | `migration/import_sqlserver_gap.py` |
| Q22 | ANSWERED: the 44 unmatched logo files were mapped (aliases, former names, teams that exist on paper); all 173 files are attached | `import_team_logos.py`, `team_logo_aliases` hint |
| Q23 | ANSWERED: rename dates are unknown, so a pseudo-random past date inside each team's match range is used (placeholder, reproducible seed) | `migration/apply_former_names.py`; give real dates to replace them |
| Q24 | ANSWERED: matches are never hard deleted: delete is soft (`deleted_at`) and can be restored; mistakes are fixed by editing the whole match, players included | A-3 |
| Q25 | ANSWERED: screenshots are never stored in the database; the provider (local, S3, a Drive link) and the behaviour (store only, or read and store) are configuration | `app.assets`, `app.screenshots` |
| Q26 | ANSWERED: merging two players keeps the old name as an alias so typing it again finds the same player | A-5 |
| Q27 | ANSWERED (2026-12-09): super rosca ignores points: only goals, assists, saves and shots at 0 for everyone on the side. Done in V16 (`v_player_match_results`, `v_team_match_results`), the bot `!ver` and the conformance suite | BR-METRICS-2b | DONE |
| Q20 | ANSWERED: per-team scores stay stored, the 4v4 total (Todo terreno) is derived | BR-RECORDS-4 |

### Skills, logos and records tasks
| ID | Task | Status |
|---|---|---|
| SK-1 | Skills, ratings, player logos and records in the schema, API and conformance suite | DONE |
| SK-2 | Load the skill grades and the old record sheet with `migration/seed_profile_data.py` | DONE |
| SK-3 | Radar chart and player card in the web UI | TODO (after F-1) |
| SK-4 | Capture match duration to derive "Que siga la fiesta" | TODO |
| SRC-1 | Restore and analyse the SQL Server backup; save its stored procedures under `legacy/sql` | DONE |
| SRC-2 | Import team logos from the Drive folder (`import_team_logos.py`) | DONE (173 files; 175 logo rows today, two added by hand later) |
| SRC-3 | Reconcile the SQL Server rows with SQLite and import the missing matches and session | DONE (`import_sqlserver_gap.py`) |
| SRC-4 | The 28 SQL Server stored procedures analysed and ported as views plus application code (nothing is ported as a procedure): see `docs/SRC-4-STORED-PROCEDURES.md` | DONE |
| DB-1 | Remove database logic listed in ADR 0003. V7: functions + one-side trigger. V8: audit triggers (app audit, X-Actor header). Left: exclusion constraints, kept on purpose | DONE (except exclusion constraints) |
| SK-5 | Apply the session-day rule (BR-SESSION-1: Mexico City local time minus 6 hours) wherever a capture channel picks the match date | BR-SESSION-1 | a match played after midnight lands on Thursday | PARTLY DONE: the Discord bot uses it (`session_day`, the container clock is UTC); screenshot reader and replay capture still TODO |

### Side tournaments, player logos and open data items
| ID | Task | Status |
|---|---|---|
| TN-1 | Side tournaments: schema, API, conformance, importer (`seed_tournaments.py`), BR-TOURNAMENT | DONE |
| TN-2 | Player logos from the Drive folder (`import_player_logos.py`): file is LOGO, `Bio` file is LOGO_ALT, extra files become old logos with a placeholder date | DONE |
| TN-4 | Side-tournament podiums: table `tournament_placements`, `PUT/GET /tournaments/{id}/placements`, records Cruz Azul and Tournament Champion | DONE |
| TN-6 | Tournament bracket type (V12 lookup), summary, logo by `logoAssetId` or `logoUrl`, Challonge link check; 4 scenarios | DONE |
| TN-5 | Podiums of the 25 side tournaments: winners, 2nd, 3rd and tied 3rd entered from the sheet "Torneos" on 2026-12-09, plus the two teams the sheet did not list (Piratas Encantadozz = Marino and Ozz, Negativos = Pepe and Hugo) | DONE |
| TN-3 | All 25 side-tournament dates are real now (loaded from the sheet and confirmed). The dates of former team names and logos were never tracked and cannot be recovered, so the consistent best-guess dates are accepted as real (decision 2026-12-09; `GET /estimated-dates` is empty) | DONE |
| DQ-1 | DONE: Fragiles = Ozz/Rafa/Vic, Aguadores = Hugo/Krane/Ozz, Los Miserables = Hugo/Krane/Vic, Tilin mazapán merged into Tilin Mazapan (`migration/merge_teams.py`, hint `team_merges`). The other rosters that played under those names in the backup (teams 154, 141, 171) stay as separate unnamed teams | DONE |
| DQ-2 | Legacy screenshots: 227 of the 234 `/uploads/...` assets now resolve (files from `legacy/data/screenshots/` copied into the upload volume under `uploads/`; `LocalAssetStorage` treats a leading `/` as relative). 7 assets (`match_migrated_*`) have no file, and 50 extra files have no match yet (kept as OCR test images) | PARTIAL (you: the 7 missing files) |
| DQ-3 | DONE: the three mixed-up 2025-06-12 matches that broke their score are corrected (`migration/fix_known_data_issues.py`, run by `load_all.sh`; goals add up, one MVP). The 4 matches without player stats have no rows in either source (accepted, score only). The 2 matches with a generic Bot on both sides are restored: V4 lets a bot play for both sides (key = match, player, side), and the two bots are named Samara (first) and Centice (second) with their stats back | DONE |
| DQ-4 | DONE: dates nobody tracked get a reproducible random past date and are flagged (`dates_estimated` on team names, team logos and player logos, `heldOnEstimated` on tournaments, V5). The loaders set them; replace with real dates whenever known | DONE |
| BOT-1 | Bots-only dashboard: the API already filters (`bots=ONLY` on `/stats/players`); build a bots page (their wins, goals, MVPs, who they played with) when the frontend starts. Bots stay out of records, awards and rankings | TODO (frontend) |
| DOC-1 | V1 is frozen after the merge of PR #8/#9: every schema change is a `V2__` file | DONE |

## 8. Suggested order for the next steps
1. Small engineering items: A-16 typed responses, A-13 health check, P0-5 `mvn verify` and Python lint, P0-7 commit check, P1-6 ETL unit tests.
2. Frontend (F-1 onward, bots dashboard BOT-1), generated client from `spec/openapi.json`.
3. Capture: C-1, C-2 (a real reader needs your decision Q8), then replay and external sources (L-1).
4. Security backlog (section 3b) before anything is exposed outside the LAN.
