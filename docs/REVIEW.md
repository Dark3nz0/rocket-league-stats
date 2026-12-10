# Review of the original blueprint (schema, ETL, starter code)

Findings from reviewing the original draft `blueprint.md` (removed from the repo after this review; last present in commit f739bab: `git show f739bab:blueprint.md`) against `legacy/schema/rocket_ia.db.sql`. Each item says what was
changed in the repo. Everything below was verified by running V1 + ETL + the Spring app on a
local PostgreSQL 16 with a synthetic SQLite file (the real `rocket_ia.db` is not in the repo). It was later re-run against the real data: see [REAL-DATA-FINDINGS.md](REAL-DATA-FINDINGS.md).

## Schema (3NF)

| # | Problem in blueprint | Fix in `V1__init_normalized_schema.sql` |
|---|---|---|
| S1 | `matches.winning_side` is derivable from the scores (transitive dependency, can drift) | Dropped. View `v_match_results` derives it. |
| S2 | `mode` free text repeated on every row | `game_modes` lookup table |
| S3 | `ingestion_source`, `role` free strings with CHECK | `ingestion_sources`, `roles` lookup tables |
| S4 | `team_members` is not populated by anything and duplicates `match_player_stats` + team ids | Dropped. View `v_team_match_roster` derives it. Later a small `team_members` table came back for teams known only from a sheet and with no matches (declared members, humans only). |
| S5 | `players.name` / `teams.name` unique is case sensitive ("Bob" and "bob" both allowed) | Unique index on `lower(name)` |
| S6 | `played_at TIMESTAMPTZ` from a date-only legacy string forces an arbitrary timezone and can shift the Thursday session date | `played_on DATE` (session date) + optional `played_at` |
| S7 | `match_player_stats.id` surrogate key plus `UNIQUE(match_id, player_id)` | Composite PK `(match_id, player_id)` |
| S8 | No non-negative CHECKs; no index on teams FKs | Added |
| S9 | `app_users.role` single column blocks multi-role | `user_roles` join table (V15 added the CAPTURER role; login by user is still not built) |
| S10 | `pending_match_uploads` had no link to the match it produced and no legacy id | `resulting_match_id`, `legacy_sqlite_id` |
| S11 | Streak/leaderboard source tables retired but no replacement shipped | Views `v_player_match_results`, `v_player_totals` |

### Additions from the tracking requirements
| # | Requirement | How it is modelled |
|---|---|---|
| R1 | Rosca / donut = team ends with 0 goals; super rosca = goals, assists, saves and shots all 0 on the end screen (points do not count since V16) | Both derived in views (`rosca_side`, `super_rosca`). The per-player `rosca` column was removed (it was a derivation). Legacy `points = 0` meaning is reported by the ETL as `ROSCA_DEFINITION_DIFF` |
| R2 | Mazapan (led and lost) | Not derivable from the final score: `matches.blue_led / orange_led` (NULL = unknown) capture it; view `mazapan_side`, plus mirror `comeback_win` |
| R3 | Weekly / quarterly / yearly tracking with differences | `week_start / quarter_start / year_start` in every result view; `v_player_period_stats`, `v_team_period_stats`, and `*_period_diff` with `*_delta` columns vs the previous active period |
| R4 | Championship weekly streaks and counts | `v_player_championship_weekly`, `v_player_championship_streaks`; counts in `v_player_totals`, `v_team_totals` |
| R5 | Teams with several names over time | `teams` (identity) + `team_names` with `valid_from / valid_to`; exclusion constraints stop overlaps; the name at match date is resolved by application code (the `team_name_on` function was removed in V7) |
| R6 | Several logos per team over time, at least LOGO + SCENE | `team_logos` + `logo_kinds` (LOGO, SCENE and the alternates LOGO_ALT, SCENE_ALT); period overlap blocked per kind; `v_team_logo_gaps` lists teams missing LOGO or SCENE |
| R7 | Track changes | `audit_log` written by the application on every core-table write (before/after JSON, `changed_by` from header `X-Actor`, origin in `changed_from`); triggers removed in V8 |
| R8 | Images not stored in DB; local / Drive now, S3 later | `assets` (provider + key) + `storage_providers`; `AssetStorage` implementations (LOCAL, URL, S3 stub), `AssetMigrationService` and `POST /admin/assets/migrate` move rows between providers |
| R10 | Final ("la final final"), crowning, unnamed teams, finals-only stats, manual mazapan | `matches.is_final` (renamed from `is_championship`; cannot be a draw); `ChampionshipService` crowns on ingest; teams resolved by roster when unnamed (labels built in application code since V7, `team_label()` removed); `v_team_final_stats`, `v_player_final_stats`, `v_champions_incomplete`; CHECK that the winner's manual `*_led` flag is not false |
| R11 | Classic stats complete everywhere | points and shots were missing from several rollups, assists and shots from team rollups; added to player/team totals, periods (+delta), finals; leaderboard also returns averages and shooting % |
| R12 | Bots as individuals outside teams | `players.is_bot`; roster view, labels, championship rosters, team stat sums ignore bots; `bots=` filter on rankings; ETL `--bot-re`; scenarios in `bots.feature` |
| R13 | Rosca per player was misread as the player's own 0 goals | Corrected: a player gets a rosca or super rosca only when the whole team does (BR-METRICS-2, 2b); the views and scenarios were fixed |
| R14 | Skills, player logos, record wall, side tournaments, session-day rule | Added after the review: tables `skills`, `player_skill_ratings`, `player_logos`, `record_definitions`, `record_entries`, `tournaments` (no stats); `played_on` is the local time minus 6 hours (BR-SESSION-1) |
| R9 | Every record has a date | Business dates (`played_on`, `won_on`, `valid_from`, `match_date`) or `created_at`; stat rows inherit the match date through the views |

Kept on purpose (not 3NF violations): `side` per player row (a fact of that
match). "One MVP per match" is NOT enforced yet because legacy data may contain ties; the
ETL reports `MULTIPLE_MVP` and the constraint is a commented line in V1 (not enabled; legacy data has matches with two MVPs).

## ETL (`migration/migrate_sqlite_to_pg.py`)

| # | Problem in blueprint | Fix |
|---|---|---|
| E1 | Missing `side` silently defaulted to BLUE (corrupts wins/losses) | Row skipped and logged as `NO_SIDE`; `--strict` aborts |
| E2 | JSON shape guessed (list / dict) without looking at data | `profile_sqlite.py` prints real shapes first; parser also handles `{"blue":[..],"orange":[..]}` and team-name sides |
| E3 | `myStats` merged blindly (nameless blob, conflicting numbers, which one wins unknown) | `players` is authoritative; `myStats` fills gaps; nameless needs `--me`; conflicts logged |
| E4 | `"BLUE" in outcome` used to decide the winner; legacy `outcome` semantics unknown (probably relative to "me") | Winner derived only from scores; `outcome` ignored |
| E5 | Names deduped case-sensitively on insert but compared with `LOWER()` in the report | One normalizer (trim, collapse spaces, case-insensitive); variants reported |
| E6 | `ON CONFLICT DO NOTHING` hid dropped rows | Every skip/drop goes to `out/etl_issues.csv` |
| E7 | Reconciliation compared only goals/mvp/roscas, ignored 2026 table, never failed | Compares matches, wins, losses, goals, mvp, roscas for all-time and 2026; exit code 2 on mismatch |
| E8 | No dry run | `--dry-run` rolls back after the report |
| E9 | Championship rows had no link to the final match | Linked when exactly one candidate match exists, else issue `AMBIGUOUS_MATCH` |
| E10 | `team_members` and tie handling absent | Ties stay `DRAW`; excluded from wins/losses |

The real file has been profiled and loaded (see REAL-DATA-FINDINGS.md). The legacy `historical_*` tables are stale, so a reconciliation mismatch is a question to answer, not always an ETL bug; the ETL exits with code 2 in that case and `load_all.sh` tolerates it. Later steps load the SQL Server gap, declared teams, former names and logos.

## Backend starter code

| # | Problem in blueprint | Fix |
|---|---|---|
| B1 | `@PreAuthorize` on a controller with auth disabled would deny every write (anonymous has no role) | URL-based rules in `SecurityConfig`: open when `app.auth.enabled=false`, VIEWER/CAPTURER/EDITOR/ADMIN rules when true |
| B2 | Repositories, `MatchIngestionPort`, application class missing: project would not compile | Added; `mvn package` passes |
| B3 | Lombok on entities, `jakarta.transaction.Transactional` | Plain Java; Spring `@Transactional` |
| B4 | Entities mapped dropped columns (`winning_side`, string `mode`) | Re-mapped to V1 |
| B5 | No validation, duplicate players in one payload not rejected | Bean Validation + duplicate check; 409 on duplicate `externalMatchId` |
| B6 | Streaks | Gaps-and-islands in `StatsQueryRepository`; a draw breaks a streak (open question Q1) |

## Blueprint and portability
`db/migrations` (schema), `spec/openapi.json` (REST contract) and `conformance/` (BDD) define the system independently of Java/React; see BLUEPRINT.md and ADRs 0001-0002. The first run of the suite found three defects in the reference implementation, fixed in the same change: a draw returned `winner: null` (contract: `"DRAW"`), a crowned team came back with its old label, and listing matches by date range returned 500 (null date parameters).

## Not yet done / risks
- Renamed squads are linked through former names (placeholder dates) and `migration/merge_teams.py` merges duplicate teams from the hint file; there is still no API to merge two teams (task A-14).
- `blue_led / orange_led` are unknown (NULL) for all legacy matches, so historic mazapans cannot be computed.
- S3 provider is a stub; Drive "view" links cannot be copied to LOCAL (direct-download links can).
- The conformance suite and OpenAPI check were run locally against the reference implementation (228 scenarios green with auth on, 210 with auth off). The GitHub workflow runs them (auth off and on) plus the bot unit tests on every PR, and both jobs are required checks (ruleset `require-conformance`, BP-2). There are no backend unit tests; the conformance suite replaced Testcontainers (A-2).
- Docker compose was verified on macOS with Colima (db, backup and backend start; conformance green).
- `JWT` login is a stub (httpBasic placeholder when auth is enabled); the shared service, read-only and capture tokens work (C-8, C-14).
