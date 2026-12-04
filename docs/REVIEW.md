# Review of the original blueprint (schema, ETL, starter code)

Findings from reviewing `blueprint.md` against `rocket_ia.db.sql`. Each item says what was
changed in the repo. Everything below was verified by running V1 + ETL + the Spring app on a
local PostgreSQL 16 with a synthetic SQLite file (the real `rocket_ia.db` is not in the repo).

## Schema (3NF)

| # | Problem in blueprint | Fix in `V1__init_normalized_schema.sql` |
|---|---|---|
| S1 | `matches.winning_side` is derivable from the scores (transitive dependency, can drift) | Dropped. View `v_match_results` derives it. |
| S2 | `mode` free text repeated on every row | `game_modes` lookup table |
| S3 | `ingestion_source`, `role` free strings with CHECK | `ingestion_sources`, `roles` lookup tables |
| S4 | `team_members` is not populated by anything and duplicates `match_player_stats` + team ids; ad-hoc teams have no stable roster | Dropped. View `v_team_match_roster` derives it. |
| S5 | `players.name` / `teams.name` unique is case sensitive ("Bob" and "bob" both allowed) | Unique index on `lower(name)` |
| S6 | `played_at TIMESTAMPTZ` from a date-only legacy string forces an arbitrary timezone and can shift the Thursday session date | `played_on DATE` (session date) + optional `played_at` |
| S7 | `match_player_stats.id` surrogate key plus `UNIQUE(match_id, player_id)` | Composite PK `(match_id, player_id)` |
| S8 | No non-negative CHECKs; no index on teams FKs | Added |
| S9 | `app_users.role` single column blocks multi-role | `user_roles` join table (RBAC-ready, still dormant) |
| S10 | `pending_match_uploads` had no link to the match it produced and no legacy id | `resulting_match_id`, `legacy_sqlite_id` |
| S11 | Streak/leaderboard source tables retired but no replacement shipped | Views `v_player_match_results`, `v_player_totals` |

Kept on purpose (not 3NF violations): `rosca` stored per row (default `points = 0`, manual
override allowed, so it is an input not a derivation); `side` per player row (a fact of that
match). "One MVP per match" is NOT enforced yet because legacy data may contain ties; the
ETL reports `MULTIPLE_MVP` and the constraint is a commented line to enable in V2.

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

Known limits until the real file is profiled: date formats other than ISO are rejected
(`BAD_DATE`); `rosca` assumed `points = 0` when absent from JSON; legacy `historical_*`
tables may themselves be stale, so a mismatch is a question to answer, not always an ETL bug.

## Backend starter code

| # | Problem in blueprint | Fix |
|---|---|---|
| B1 | `@PreAuthorize` on a controller with auth disabled would deny every write (anonymous has no role) | URL-based rules in `SecurityConfig`: open when `app.auth.enabled=false`, VIEWER/EDITOR/ADMIN rules when true |
| B2 | Repositories, `MatchIngestionPort`, application class missing: project would not compile | Added; `mvn package` passes |
| B3 | Lombok on entities, `jakarta.transaction.Transactional` | Plain Java; Spring `@Transactional` |
| B4 | Entities mapped dropped columns (`winning_side`, string `mode`) | Re-mapped to V1 |
| B5 | No validation, duplicate players in one payload not rejected | Bean Validation + duplicate check; 409 on duplicate `externalMatchId` |
| B6 | Streaks | Gaps-and-islands in `StatsQueryRepository`; a draw breaks a streak (confirm: see open question Q5) |

## Not yet done / risks
- No automated tests (Testcontainers needs Docker; not available where this was built).
- Docker compose files were not run (no Docker on the build machine); Postgres 16 was used directly.
- `JWT` login is a stub (httpBasic placeholder when auth is enabled).
