# System Overview (team reference)

Light, high-level description of how the system works and why the data is shaped the way it is.
Audience: contributors. Companion docs: [SHOWCASE.md](SHOWCASE.md) (what is tracked / dashboards),
[TASKS.md](TASKS.md) (plan), [REVIEW.md](REVIEW.md) (design decisions), [CONTRIBUTING-SETUP.md](CONTRIBUTING-SETUP.md) (setup).
Source of truth for the schema: `db/migrations/V*.sql` (repo root, technology neutral). The system is defined by a technology-neutral blueprint (schema + REST contract + executable behaviour tests): see [BLUEPRINT.md](BLUEPRINT.md).

## 1. Shape of the system

```mermaid
flowchart LR
    subgraph Capture
        M[Manual form] --> P
        S[Screenshot OCR - phase 3] --> P
        R[Replay tools - phase 4] --> P
    end
    P[MatchIngestionPort] --> API[Spring Boot REST API /api/v1]
    API --> DB[(PostgreSQL 16<br/>tables + views)]
    API --> ST[AssetStorage<br/>LOCAL / URL / S3]
    FE[One web app: dashboards, capture, admin; native app far future] --> API
    ETL[migration/ legacy load: SQLite, SQL Server backup, sheets, Drive logos] --> DB
```

- **Backend**: Java 21, Spring Boot 3.3, Flyway migrations, OpenAPI at `/v3/api-docs`. Stateless.
- **DB**: PostgreSQL. Raw facts live in tables; every metric is a view. No summary tables.
- **Ingestion**: every capture channel produces an `IngestMatchCommand` and calls `MatchIngestionPort`. Validation and player/team resolution live there once.
- **Assets**: images are never in the DB. `assets` stores provider + key; `AssetStorage` implementations resolve them.
- **Auth**: dormant (`APP_AUTH_ENABLED=false`). Tables `app_users`, `roles`, `user_roles` and URL rules in `SecurityConfig` are ready; JWT login is a later task.

## 2. Key concepts
- **Final ("la final final")**: last match of a session, flagged `matches.is_final`. It cannot be a draw. Ingesting a final **crowns** the winner in the same transaction: a `championships` row + roster is created, and the optional `crowning` payload (`teamName`, logo/scene asset or URL) names and decorates the team **only if it has none yet**. The response says what is still missing (`needsName`, `needsLogo`, `needsScene`); `GET /stats/finals/crowning-todo` lists every champion still incomplete.
- **Unnamed teams**: a team is an identity, not a name. When a side has no team name, the team is the one that already fielded exactly that roster, else a new unnamed team is created. It accumulates stats like any other; the team label (`v_team_roster_label`, `TeamLabelSql`) shows its roster (`Ana / Cy`) until someone names it. If a name arrives later (e.g. at the crowning), the existing team is named, history stays attached.
- **Mazapan is manual**: never computed from score. Humans enter `blue_led / orange_led` ("was ahead at some point"; NULL = unknown). The API/DB reject impossible input (the winner cannot be `led = false`). The UI calls "mazapan" the team that led and lost.
- **Finals-only stats**: every result view carries `is_final`; `v_team_final_stats`, `v_player_final_stats` and `/stats/finals/*` answer "how many finals reached / won".

## 3. Data model
Full diagram with every column and key: [ER-DIAGRAM.md](ER-DIAGRAM.md) (generated from the migrations by `spec/tools/er_diagram.py`). The one below shows the main relationships.

```mermaid
erDiagram
    players ||--o{ match_player_stats : plays
    matches ||--o{ match_player_stats : has
    teams ||--o{ team_names : "named over time"
    teams ||--o{ team_logos : "logos over time"
    teams ||--o{ matches : "blue / orange"
    game_modes ||--o{ matches : mode
    assets ||--o{ team_logos : image
    assets ||--o{ matches : screenshot
    assets ||--o{ pending_match_uploads : screenshot
    storage_providers ||--o{ assets : "LOCAL / URL / S3"
    championships ||--o{ championship_roster : winners
    teams ||--o{ championships : won
    players ||--o{ championship_roster : member
    players ||--o{ player_skill_ratings : graded
    skills ||--o{ player_skill_ratings : skill
    players ||--o{ player_logos : represents
    assets ||--o{ player_logos : image
    teams ||--o{ team_members : declared
    players ||--o{ team_members : member
    tournaments ||--o{ tournament_format_links : formats
    tournaments ||--o{ tournament_placements : podium
    players ||--o{ tournament_placements : placed
    tournament_formats ||--o{ tournament_format_links : format
    assets ||--o{ tournaments : logo
    record_definitions ||--o{ record_entries : claims
    logo_kinds ||--o{ team_logos : kind
    logo_kinds ||--o{ player_logos : kind
    ingestion_sources ||--o{ matches : source
    audit_log {
        text row_pk
    }
    known_bot_names {
        text name
    }
    app_users ||--o{ user_roles : has
    roles ||--o{ user_roles : role
```

### Tables (facts)
| Table | Purpose | Notes |
|---|---|---|
| `players` | people | name unique case-insensitively |
| `player_aliases` | old names of merged players | typing an old name finds the same player |
| `teams` | team identity only | name and logo are history tables |
| `team_names` | names with `valid_from/valid_to` | NULL = unbounded; gist exclusion blocks overlaps per team and per name |
| `team_logos` | logos with validity, kind `LOGO`, `SCENE`, `LOGO_ALT` or `SCENE_ALT` | no overlap per (team, kind) |
| `team_members` | members declared for teams known only from outside the match data | humans only |
| `matches` | one row per match | `is_final` (la final final), `played_on` date, scores, optional `blue_led/orange_led/went_overtime` (NULL = unknown), `image_asset_id` |
| `match_player_stats` | one row per player per match | PK (match_id, player_id); points, goals, assists, saves, shots, own_goals, mvp, side |
| `championships`, `championship_roster` | title record (team, date, final match) and its players | created automatically when a final is ingested; one per final match |
| `assets`, `storage_providers` | image location | unique (provider, key) |
| `pending_match_uploads` | capture drafts: every screenshot upload, with status PENDING / OCR_READY / COMPLETED / DISCARDED, payload (JSON), `source` (SCREENSHOT, DISCORD, MOBILE_APP), `external_ref` (dedupe), `reader_code`, `requested_by` | see BR-DRAFTS |
| `game_modes`, `ingestion_sources`, `roles`, `logo_kinds` | lookups | |
| `app_users`, `user_roles` | dormant auth | |
| `audit_log` | change history | written by the application on every core-table write, before/after JSON, `changed_by` from header `X-Actor` |

### Classic stats: where each one shows up
Stored per player per match in `match_player_stats`: **points** (in-game Score), **goals, assists, saves, shots**, own goals, MVP. Rolled up by views (totals; averages are computed by the API):

| Stat | player match | player totals / leaderboard | team totals | week/quarter/year (+delta) | finals |
|---|---|---|---|---|---|
| points | yes | yes | yes | yes | yes |
| goals | yes | yes | `goals_for` = match score | yes | yes |
| assists | yes | yes | yes | yes | yes |
| saves | yes | yes | yes | yes | yes |
| shots | yes | yes (+ shooting %) | yes | yes | yes |

### Bots
A bot is a `players` row with `is_bot`. It keeps individual stats, but team identity, rosters, labels, championship rosters and team stat sums ignore it (so {A, B, bot X} = {A, B, bot Y}). Rankings exclude bots unless `bots=INCLUDE|ONLY`. Bots have fixed names kept in `known_bot_names`; a player created with a registered name is a bot automatically.

### Skills, player logos and records
| Table / view | What it holds |
|---|---|
| `skills` | the nine graded skills (code, Spanish name, description) |
| `player_skill_ratings` | grade 0..5 per player, skill and date; history is kept, `v_player_skills_current` gives the latest |
| `team_logos` kinds | `LOGO`, `SCENE` and the alternates `LOGO_ALT`, `SCENE_ALT` (a team's second logo / scene) |
| `player_logos` | representative image of a player over time (same asset and no-overlap rules as team logos) |
| `tournaments`, `tournament_formats`, `tournament_format_links`, `tournament_bracket_types` | side tournaments (no stats): name, formats, Challonge link, bracket type, summary, organizer, rules, one logo (`logo_asset_id`, does not change over time) |
| `tournament_placements` | podium (place 1-3, one row per player) entered by hand; feeds Cruz Azul and Tournament Champion |
| `record_definitions` | the record catalogue with its `source`: DERIVED, NEEDS_DEFINITION, NEEDS_DATA (`lowest_wins` for records where the smallest value holds it) |
| `record_aliases` | other names of a record (Caliente = Señor de las roscas) |
| `record_entries` | hand-entered claims (old record sheet and records the system cannot compute) |
| `v_record_candidates`, `v_record_current` | every candidate value per derived record and the current holder(s) |

### Not stored on purpose (derived)
winner, rosca, super rosca, mazapan, comeback win, streaks, team rosters, totals, per-period numbers.
Storing them would add transitive dependencies (3NF) and they would drift when a score is corrected.

### Views (the analytics layer)
| View | Grain | Use |
|---|---|---|
| `v_match_results` | match | winner, `rosca_side`, `mazapan_side`, names as of the match date, week/quarter/year buckets |
| `v_player_match_results` | player x match | result, rosca, super_rosca, mazapan, comeback_win |
| `v_team_match_results` | team x match | same, team level, with summed player stats |
| `v_team_match_roster` | team x match x player | derived lineup |
| `v_player_totals`, `v_team_totals` | player / team | all-time totals, championships count |
| `v_player_period_stats`, `v_team_period_stats` | entity x WEEK/QUARTER/YEAR | counts per period |
| `v_player_period_diff`, `v_team_period_diff` | same | adds `*_delta` vs previous active period |
| `v_player_championship_weekly`, `v_player_championship_streaks` | player x championship week | weekly WIN/LOSS and longest streaks |
| `v_team_current`, `v_team_logo_gaps` | team | current label (name or roster), `has_name`, logo/scene asset ids; teams missing one |
| `v_team_final_stats`, `v_player_final_stats` | team / player | finals played, won, lost, goals, mazapans in finals, first/last final |
| `v_champions_incomplete` | championship | champions still without name / logo / scene |

## 4. Metric definitions (single source of truth)
| Metric | Definition | Where |
|---|---|---|
| Win / loss / draw | compare final scores | `v_match_results.winning_side` |
| Rosca (donut), BR-METRICS-2 | team finished with 0 goals; each of its players also gets it (never a single player's 0) | `rosca_side`, `rosca` (team and player views) |
| Super rosca, BR-METRICS-2b | every player on the team (bots included) is at 0 in goals, assists, saves and shots (points do not count); each player on it also gets it | `super_rosca` (team and player views) |
| Mazapan | team led at some point (`*_led`, entered by hand) and lost. Unknown = no mazapan | `mazapan_side` |
| Comeback win | won while the loser had `*_led` | `comeback_win` |
| Streak | consecutive results ordered by `(played_on, match_id)`; a draw breaks it (open question Q1) | `StatsQueryRepository` (gaps-and-islands) |
| Championship week streak | consecutive championship weeks in which the player took part, win = in winning roster | `v_player_championship_streaks` |
| Week / quarter / year | `date_trunc` of `played_on`; weeks start Monday | views |

To change a definition, change the view in a new migration (as V16 did for super rosca) and the number changes everywhere; no data rewrite.

## 5. Time dimension rules
- Every fact has a business date (`played_on`, `won_on`, `valid_from`, `match_date`) or `created_at`.
- Names and logos are looked up **as of a date** (inline in views and in `TeamLabelSql`; no DB function). Old matches keep showing the name the team had then.
- Renaming = close the current row on the effective date and open a new one (`POST /teams/{id}/rename`). Same for logos.

## 6. API surface (v1, contract-first)
| Area | Endpoints |
|---|---|
| Matches | `POST/GET /matches` (`finalsOnly=true` for finals), `GET /matches/{id}`; posting a final also crowns the winner |
| Players | `GET/POST /players` |
| Teams | `GET /teams`, `GET /teams/{id}/names`, `POST /teams/{id}/rename`, `GET/POST /teams/{id}/logos`, `GET /teams/logo-gaps` |
| Finals | `GET /stats/finals/teams`, `/stats/finals/players`, `/stats/finals/crowning-todo` (year or from/to optional) |
| Stats | `GET /stats/players`, `/stats/players/periods`, `/stats/teams`, `/stats/teams/periods` (filters: year, from/to, type) |
| Bots | `GET/POST /admin/bots` (registry of known bot names) |
| Assets | `POST /assets` (upload), `POST /assets/url`, `GET /assets/{id}`, `GET /assets/{id}/content`, `POST /admin/assets/migrate` |

Errors are RFC 9457 problem documents (`application/problem+json`); overlapping dates, duplicates or a second final on a date return 409. `GET /matches` caps `size` at 100 and rejects `from` after `to` with 400.

Editing and history: `PUT /matches/{id}` (fix typos, may change the player list), `DELETE /matches/{id}` (soft delete, `matches.deleted_at`; matches are never hard-deleted), `POST /matches/{id}/restore`; `PUT /players/{id}` (rename, bot flag), `POST /players/{id}/merge` (old names kept in `player_aliases`); `GET /championships`; `GET /admin/audit` (audit trail with actor and origin). Stats filters: game mode, championship only, last N sessions, quarter, team colour. Drafts: every screenshot is a persistent draft (`GET /matches/drafts`, `PUT /matches/drafts/{id}`, `POST /matches/drafts/{id}/confirm|discard`; `externalRef` makes uploads idempotent, `source` is SCREENSHOT, DISCORD or MOBILE_APP). Reading is a configurable strategy (`app.screenshots.reader`, ordered engines such as `CLAUDE_VISION,NONE`). Screenshots: files never go in the DB; storage provider is configurable (local, S3, Drive link) and `app.screenshots.mode` is `STORE_ONLY` or `READ_AND_STORE`; size and type limits in `app.assets.*`; orphan cleanup via `AssetCleanupController`.

Added endpoints: `GET /skills`, `GET|PUT /players/{id}/skills[?history=true]`, `GET|POST /players/{id}/logos`, `GET /records[?source=]`, `POST /records/{code}/claims`. Rules: BR-SKILLS, BR-PLAYER-LOGO, BR-RECORDS, BR-SESSION in [BLUEPRINT](BLUEPRINT.md).
Nights and rivalries: `GET /sessions`, `GET /sessions/{date}`, `GET /stats/head-to-head/teams|players`, `GET /stats/players/streaks` (BR-SESSIONS, BR-H2H, BR-STREAK). Estimated dates: `GET /estimated-dates` (worklist), `PUT /teams/{id}/names/{nameId}`, `PUT /teams/{id}/logos/{logoId}`, `PUT /players/{id}/logos/{logoId}` (BR-DATES). Side tournaments: `GET|POST /tournaments`, `GET|PUT /tournaments/{id}` (fields `challongeUrl`, `bracketType`, `summary`, `logoUrl` or `logoAssetId`), `GET|PUT /tournaments/{id}/placements` (BR-TOURNAMENT). Loaded by `migration/seed_tournaments.py`; player logos by `migration/import_player_logos.py`.

## 7. Extension points
| To add | Do |
|---|---|
| A capture channel (OCR, BakkesMod, Ballchasing) | build an `IngestMatchCommand`, call `MatchIngestionPort`; set `ingestionSource` and `externalMatchId` for dedupe |
| A new metric | add a column or view in a new Flyway migration; expose via `StatsQueryRepository` |
| A storage backend | implement `AssetStorage`, add a row to `storage_providers`; flip `app.assets.default-provider`; run `POST /admin/assets/migrate?from=X&to=Y` |
| Roles / login | fill `app_users` + `user_roles`, enable `APP_AUTH_ENABLED`, add JWT (task L-2) |
| Hosting move (Pi / cloud) | images are multi-arch; only env vars change (datasource, assets provider) |

## 8. Operational notes
- Local stack: `docker compose up -d` (Postgres, daily `pg_dump` sidecar into `./backups`, backend).
- Schema changes: new Flyway file, never edit an applied one. V1 is frozen since PRs #8 and #9 were merged (it was edited in place before that); changes go in a new numbered file (`V2` seeds the bot names, `V3` adds tournament podiums and finishes the records, `V4` lets a bot play for both sides of a match, `V5` flags estimated dates, `V6` adds the night and head-to-head views, `V7` and `V8` remove the database functions and audit triggers, `V9` adds the audit origin, `V10` soft-deletes matches, `V11` adds player aliases, `V12` tournament bracket types and summary, `V13` and `V14` capture drafts, `V15` the CAPTURER role, `V16` makes super rosca ignore points).
- Legacy import: `migration/profile_sqlite.py`, `migrate_sqlite_to_pg.py --dry-run`, then `migration/load_all.sh` (SQLite ETL, skills and records, SQL Server gap, declared teams, former names, logos, tournaments); issues land in `migration/out/etl_issues.csv`; the audit log records the load as `etl-migration`.
- Known gaps are tracked in [REVIEW.md](REVIEW.md) "Not yet done / risks".
