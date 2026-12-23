# Blueprint: the technology-neutral definition of the system

The system must be rebuildable in another stack (Python, Go, .NET, Node...) without losing behaviour.
Only two decisions are fixed; everything else is replaceable.

| Fixed (immovable) | Replaceable |
|---|---|
| **PostgreSQL schema**: `db/migrations/*.sql` | Backend language / framework (today Java + Spring Boot) |
| **REST contract**: `spec/openapi.json` + `/api/v1` | Frontend (today React + TypeScript; Angular, Vue, native...) |
| | ORM / data access, build tool, hosting, image storage backend |

The blueprint is these four artifacts. If they pass together, an implementation is correct:

| Artifact | Location | Answers |
|---|---|---|
| Database schema (tables, views, constraints) | `db/migrations/` | what is stored and which numbers are derived |
| REST contract | `spec/openapi.json` | what can be asked, request/response shapes |
| Behaviour (BDD scenarios) | `conformance/features/*.feature` | what must happen, in business terms |
| Rules and conventions | this document | everything the three above do not say |

Rule of thumb: **if a behaviour is not in one of the four, it is not guaranteed.** Add it.

## 1. How to rebuild the system in a new technology
1. Start PostgreSQL 16 and apply `db/migrations/*.sql` in order (any Flyway-compatible tool, or `psql -f`). Do not change the schema to suit your ORM; adapt the ORM.
2. Implement the endpoints of `spec/openapi.json`. Keep JSON field names, status codes and error shapes exactly.
3. Implement the rules in section 3 (the parts the database cannot enforce).
4. Run the conformance suite against it: `BASE_URL=http://localhost:PORT behave conformance/features`. Green = conformant.
5. Run `python spec/tools/openapi.py check http://localhost:PORT`. No drift = contract honoured.
6. Point the existing frontend at it; nothing in the frontend should change.

A frontend only depends on `spec/openapi.json`: generate its API client from that file, never from backend code.

## 2. What lives where
- **Database enforces**: uniqueness (case-insensitive names), non-negative numbers, final cannot be a draw, "was ahead" flags consistent with the score, no overlapping name/logo periods, every derived metric (views).
- **Implementation must do** (section 3): validation, player/team resolution, crowning, asset storage, error mapping, auth.
- **Both sides share** the metric definitions: they exist once, as SQL views. An implementation reads metrics from the views and does not recompute them.

## 3. Business rules (traceable to scenarios)
`Feature` = the tag in `conformance/features`. A rule with no scenario is a **gap**; close it before relying on it.

### Classic stats `@BR-STATS`
- BR-STATS-1 Per player per match the system stores **points** (the in-game Score column), **goals, assists, saves, shots**, plus own goals and MVP. All are integers >= 0 (negative is 400).
- BR-STATS-2 Rollups per player, per team, per week/quarter/year and for finals expose all five (totals), per-match averages and shooting % (goals / shots) for players.
- BR-STATS-3 Team stat sums count the team's human players only; the team's goals are its match score.
- Not tracked (version 10, see section 6): the rest of the replay-file stats (possession time, idle time, air goals...).

### Bots `@BR-BOTS`
- BR-BOTS-1 A bot is a player with `bot: true`. Bots have their own individual stats like anyone else.
- BR-BOTS-2 Bots are **not team members**: they are ignored when identifying a team, its roster label and its championship roster. {A, B, bot X} and {A, B, bot Y} are the same team.
- BR-BOTS-3 Team stat sums exclude bots; `super_rosca` looks at everyone on that side of the end screen, bots included.
- BR-BOTS-4 Player rankings exclude bots by default: `bots=EXCLUDE|INCLUDE|ONLY` on `/stats/players`, `/stats/players/periods`, `/stats/finals/players`.
- BR-BOTS-6 Bot names are fixed: registered names (`POST /api/v1/admin/bots`, table `known_bot_names`) make a newly created player a bot automatically; a name already used by a human cannot be registered (409).
- BR-BOTS-7 A bot may play for both sides of one match (the stat key is match + player + side); a human may not (400 on ingestion; the rule lives in the application, ADR 0003). Bots keep full individual stats so they can have their own dashboard (`bots=ONLY`), but never hold records, awards or rankings.
- BR-BOTS-5 A known human cannot be recorded as a bot (400). A final needs a human on the winning side (400). Bots never receive titles.

### Players `@BR-PLAYER`
- BR-PLAYER-1 Names are unique ignoring case and outer spaces; creating a duplicate is 409.
- BR-PLAYER-2 Blank name is 400.
- BR-PLAYER-3 `GET /players/{id}` returns the profile (aliases, number of matches, first and last night); `GET /players/{id}/matches?page&size` the match history, newest first. Unknown id is 404.
- BR-PLAYER-4 `PUT /players/{id}` renames and/or (de)activates. The old name stays as an alias. A name already used by another player or alias is 409.
- BR-PLAYER-5 Aliases (`POST /players/{id}/aliases`, `DELETE /players/{id}/aliases/{alias}`): a typed name that matches an alias resolves to that player, in matches and everywhere else a name is looked up. Names and aliases share one case-insensitive namespace.
- BR-PLAYER-6 `POST /players/{id}/merge {intoPlayerId}` moves match stats, championships, team members, ratings, logos, record entries and podium places to the other player, keeps the merged name and its aliases as aliases of the target and removes the merged player. 409 when both were in the same match on the same side, 400 for itself or a bot with a human, 404 for an unknown player.

### Recording a match `@BR-INGEST`
- BR-INGEST-1 Required: `playedOn`, scores >= 0, at least one player, side is `BLUE` or `ORANGE`. Violations are 400.
- BR-INGEST-2 A player appears once per match (ignoring case); otherwise 400.
- BR-INGEST-3 Players are found by name ignoring case; unknown names create the player.
- BR-INGEST-4 `mode` is upper-cased; missing means `UNKNOWN`.
- BR-INGEST-5 `externalMatchId` is imported once; a second time is 409 (idempotent capture from tools). The id is unique among active matches only (V17): a soft-deleted match frees it, and restoring that match while another active one uses the id is 409.
- BR-INGEST-6 Success is 201 with `Location`, body is the full match including derived fields (`winner`, `roscaSide`, `mazapanSide`).
- BR-INGEST-7 `imageUrl` becomes an asset (see assets).
- BR-INGEST-9 `PUT /matches/{id}` replaces the whole match with the same body and rules as POST (a typo in a name, a score, the players on a side). The champion of a final is re-evaluated; a second final on the date is 409. Unknown id is 404 and a rejected edit changes nothing.
- BR-INGEST-10 `DELETE /matches/{id}` is a soft delete (204): the match leaves every list, statistic, record and champion list but stays in the database. `POST /matches/{id}/restore` undoes it (a final needs its night to be free). Deleting twice or restoring a match that is not deleted is 404. Matches are never removed for good.
- BR-INGEST-11 `GET /matches`: `from` after `to` is 400; page size is capped at 100.
- BR-INGEST-12 Dates in bodies and filters (`playedOn`, `from`, `to`, `date`, session day) must fall in years 1900 to 2100; anything else is 400.
- Gap: unknown `ingestionSource` value handling.

### Leaderboard filters `@BR-STATS-FILTERS`
- BR-FILTER-1 `/stats/players` and `/stats/teams` accept, besides `from`, `to` and `year`: `mode` (2V2, 3V3, 4V4, UNKNOWN, any case), `finalsOnly` (championship matches only), `side` (BLUE or ORANGE: the team colour), `quarter` (1-4) and `lastSessions` (the last N nights that have matches). Filters combine.
- BR-FILTER-2 A bad value is 400. The championship count of a leaderboard follows the date, quarter and lastSessions filters.

### Championships `@BR-CHAMPIONSHIPS`
- BR-CHAMP-1 `GET /championships` lists who won each night, newest first, with the roster (`from`, `to`, `year`, `limit`). A night without a final has no champion. Champions are created by recording a final and fixed by editing or deleting it.

### Derived metrics `@BR-METRICS`
- BR-METRICS-1 `winner` is `BLUE`, `ORANGE` or `DRAW`, from the scores only.
- BR-METRICS-2 **Rosca** (donut): the whole team finished with 0 goals while the rival scored. It is tracked at team level and at player level: every player on that team gets the rosca. A player with 0 goals on a team that scored has no rosca.
- BR-METRICS-2b **Super rosca**: every player on the team (bots included) shows 0 in goals, assists, saves and shots on the end screen (points do not count, decision Q27, V16). It is tracked at team level and at player level: every player on that team gets it. A player at 0 on a team where anyone has a stat has no super rosca.
- BR-METRICS-3 Mazapan is **entered by hand** (`blueLed`, `orangeLed`: was ahead at some point; null = unknown). `mazapanSide` is the side that led and lost. It is never inferred from the score.
- BR-METRICS-4 The winner cannot be sent with its led flag `false`; that is 400. A comeback win is a win where the rival led.
- BR-METRICS-5 A draw counts as neither win nor loss.

### Streaks `@BR-STREAKS`
- BR-STREAKS-1 Ordered by `(playedOn, match id)`. A draw breaks a streak. (Open question Q1.)

### Teams `@BR-TEAMS`
- BR-TEAMS-1 A team is an identity; a name is optional. A side without a team name is the team that already fielded exactly that set of players, else a new unnamed team. Unnamed teams are labelled by their players, joined with ` / ` in alphabetical order.
- BR-TEAMS-2 A given team name is resolved among names valid on the match date (else the most recent holder); unknown names create a team, or name an unnamed team with the same roster.
- BR-TEAMS-3 Renaming closes the current name on the effective date and opens the new one. Matches show the name valid on their date.
- BR-TEAMS-4 Logos have a kind (`LOGO`, `SCENE`) and validity dates. A new logo closes the previous one of that kind. Overlapping periods are 409. `GET /teams/logo-gaps` lists teams missing a kind.

### Finals `@BR-FINALS`
- BR-FINALS-1 A final cannot be a draw (400) and must include players of the winning side.
- BR-FINALS-2 Recording a final crowns the winner once: a championship with the winning roster is created.
- BR-FINALS-3 `crowning.teamName`, logo and scene apply only if the team has none yet; they never replace existing ones.
- BR-FINALS-4 The response reports what is missing (`needsName`, `needsLogo`, `needsScene`); `GET /stats/finals/crowning-todo` lists all incomplete champions.
- BR-FINALS-5 `/stats/finals/*` count final matches only. `GET /matches?finalsOnly=true` lists them.
- BR-FINALS-6 At most one final per session date: a second final on the same date is rejected with 409. A session may have no final.

### Periods `@BR-PERIODS`
- BR-PERIODS-1 Weeks start Monday; quarters and years are calendar. `*_delta` compares with the previous period in which the entity played, not the previous calendar period.
- BR-PERIODS-2 Unknown `type` is 400.

### Assets `@BR-ASSETS`
- BR-ASSETS-1 Images are never in the database: an asset is (provider, key). Providers: `LOCAL`, `URL`, `S3`.
- BR-ASSETS-2 The same external link is the same asset. Only http(s) links are accepted (400).
- BR-ASSETS-3 `GET /assets/{id}/content` streams local files and redirects (302) for links and object storage.
- BR-ASSETS-4 `POST /admin/assets/migrate` moves assets between providers without touching other tables. Source files are not deleted.
- BR-ASSETS-5 Uploads are limited by configuration (`APP_ASSETS_MAX_BYTES`, default 10 MB, 413; types png, jpeg and webp, 415) and the file content must match its type (400). Google Drive share links are stored as direct links.
- BR-ASSETS-6 `GET /admin/assets/orphans` lists assets nothing points to (older than 24 h); `DELETE` with `confirm=true` removes them.
- Gap: migration needs a writable provider other than LOCAL; covered by unit tests of the reference implementation only.

### Screenshots `@BR-SCREENSHOTS`
- BR-SHOT-1 `POST /matches/screenshot` stores the image through the default asset provider and returns the asset, the `mode` and a `readerStatus`. With `APP_SCREENSHOT_MODE=STORE_ONLY` (default) nothing is read. With `READ_AND_STORE` and an installed reader (`APP_SCREENSHOT_READER`) the response carries a `draft` match to check; it is never saved by itself. No reader installed gives `NOT_CONFIGURED`.
- BR-SHOT-2 `POST /matches/{id}/image` attaches a screenshot to an existing match (404 unknown). The match body of POST and PUT can also carry `imageAssetId` or `imageUrl`.
- BR-SHOT-3 Every screenshot upload creates a persistent draft (`pending_match_uploads`, V13): status PENDING (image only) or OCR_READY (a payload exists). Optional parameters: `externalRef` (for example `discord:<message id>`; a second upload with the same ref stores nothing and returns the existing draft with `duplicate: true`), `source` (SCREENSHOT, DISCORD, MOBILE_APP; unknown is 400) and `playedOn` (day to use when the image has none; default today). The result also carries `draftId` and `reader`.
- BR-SHOT-4 Reading is a strategy: `app.screenshots.reader` is an ordered list of engine codes (for example `CLAUDE_VISION,NONE`). Each engine is a `ScreenshotReader`; the first one that returns a draft wins, an engine that fails is logged and skipped, an unknown code stops startup. No engine is required: a person can always type the match. `CLAUDE_VISION` needs `ANTHROPIC_API_KEY`; without it, it reads nothing. `PYTHON_OCR` calls the local `ocr` service (`ocr-py/`, no API key, no cost per photo): it returns a draft plus review flags, and with `APP_SCREENSHOT_PYTHON_OCR_REJECT_REVIEW=true` a reading that needs review is skipped so the next engine (for example `PYTHON_OCR,CLAUDE_VISION,NONE`) reads it.

### Drafts `@BR-DRAFTS`
- BR-DRAFT-1 `GET /matches/drafts[?status=]` (latest 100) and `GET /matches/drafts/{id}` (404 unknown) show a draft: status, source, reader, requestedBy (the `X-Actor` of the upload, for chat bots use `discord:<user id>`), image, payload, resulting match.
- BR-DRAFT-2 `PUT /matches/drafts/{id}` replaces the payload with a validated match body (status becomes OCR_READY). `POST /matches/drafts/{id}/confirm` creates the match with the normal ingestion rules, using the stored payload or the body sent as last corrections; it fills `playedOn`, `imageAssetId`, `ingestionSource` and `externalMatchId` (the externalRef) when missing, and the draft becomes COMPLETED with `resultingMatchId`. A draft with no match data gives 400.
- BR-DRAFT-4 A draft can exist before its photo: `POST /matches/drafts` (idempotent by `externalRef`) with an optional partial body; `PATCH /matches/drafts/{id}` merges fields (null removes one, arrays are replaced); `POST /matches/drafts/{id}/image` attaches the photo and, when a reader is configured, only fills the fields that were not typed. Validation happens at confirm.
- BR-DRAFT-5 A game can have two screenshots. `POST /matches/drafts/{id}/image?kind=ROSTER|SCOREBOARD` (default SCOREBOARD; also `kind` on `POST /matches/screenshot`) appends evidence: ROSTER is the screenshot taken when the game starts (only names, sides, bot flags, mode and team names count; its numbers are ignored), SCOREBOARD is the final table. Each draft keeps its evidence (`evidence[]`, newest SCOREBOARD and newest ROSTER are the ones merged); the same image sent twice to one draft is stored once (sent again with another explicit kind it is relabelled). Players that are bots are keyed by name, side and position, so several bots may share a name (even on both sides). The reading runs outside any transaction or lock. Unknown kind is 400.
- BR-DRAFT-6 The payload of a draft is merged from its layers, field by field: typed values (`POST`/`PATCH`/`PUT`, bot commands, the web or mobile app) over the final scoreboard over the roster screenshot over nothing. Players are matched by canonical name (aliases resolved), not by position. When a person typed players, that list says who is in the match and screenshots only add numbers to those rows (an unmatched scoreboard row is ignored); otherwise the rows of both screenshots are united. A disagreement (typed score vs scoreboard, a side that differs, a roster player missing from the final table, a scoreboard player missing from the roster) is listed in `conflicts[]` of `GET /matches/drafts/{id}`; the higher source already won. These cover the capture scenarios: A roster screenshot, final screenshot, typed corrections; B typed roster, final screenshot; C everything typed; D roster screenshot, everything else typed.
- BR-DRAFT-9 `POST /matches/drafts/{id}/dry-run` runs the whole ingestion (players, teams, crowning) in a transaction that is always rolled back and answers with what would be saved (`persisted=false`, scores, teams, players, champion); the draft stays open and unchanged, and nothing is written to matches, players, teams or the audit log. Screenshots already uploaded stay as assets and are removed by the orphan cleanup if the draft is discarded.
- BR-DRAFT-8 `DELETE /matches/drafts/{id}/evidence/{evidenceId}` removes one screenshot of an open draft (404 when it is not that draft's); the payload, image and reader are recomputed from what is left. `GET /matches/drafts/{id}` also lists `evidence[].id` and `sources[]` (which of typed, scoreboard, roster feed the payload).
- BR-DRAFT-7 Clients do not remember draft ids. `GET /matches/drafts/open[?date=]` returns the open draft (status PENDING or OCR_READY, latest, optionally of one day), 404 when none. `POST /matches/drafts/open` (`matchDate`, `source`) returns it or starts an empty one (serialised, so two clients never create two). `POST /matches/drafts/open/image?date=&source=&kind=` attaches a screenshot to it (kind defaults to AUTO: a reading with 0-0 and every number zero is ROSTER, anything else SCOREBOARD; without a reader AUTO means SCOREBOARD, and the latest SCOREBOARD wins). A `PATCH` that sends back the players list only stores as typed what the person changed: values equal to what the draft already shows (a missing number counts as 0) are not turned into typed values, so screenshot numbers stay replaceable by a later screenshot.
- BR-MATCHUP-1 `GET /teams/resolve` finds a team by name (any name it ever had) or by the exact set of human players that already played together; unknown roster = `known:false`.
- BR-MATCHUP-2 `GET /stats/matchup` and `GET /stats/teams/{id}/profile` compute record, goals, win chance (wins + half draws, smoothed), rosca / super rosca / mazapan frequency, colors, streaks and form from `v_team_match_results`, bounded by `date`, `from`, `to`, `finalsOnly`.
- BR-DRAFT-3 `POST /matches/drafts/{id}/discard` marks it DISCARDED. A COMPLETED or DISCARDED draft cannot be edited, confirmed or discarded again (409).

### Cross-cutting
- BR-ERR-1 Errors are RFC 9457 problem documents: 400 invalid input, 404 unknown id, 409 conflict (duplicates, overlapping periods). See BR-ERRORS-1.
- BR-AUDIT-1 Every insert/update/delete on core tables is recorded in `audit_log` by the application (table, row key, action, old/new row as JSON, `changed_by`). The actor is the request header `X-Actor` when present. Bulk ETL loads are not audited. Read with `GET /api/v1/admin/audit` (filters table, rowPk, changedBy, limit).
- BR-AUTH-2 Machine clients use bearer tokens, one per role: `APP_READONLY_TOKEN` VIEWER, `APP_CAPTURE_TOKEN` CAPTURER (add matches via drafts, screenshots or POST /matches; no edit or delete), `APP_SERVICE_TOKEN` EDITOR, `APP_ADMIN_TOKEN` ADMIN (maintenance scripts only, never a bot). Only the admin token reaches `/admin`.
- BR-AUTH-1 Auth is dormant (`APP_AUTH_ENABLED=false`). When enabled: reads need any role (VIEWER/CAPTURER/EDITOR/ADMIN), writes EDITOR/ADMIN (CAPTURER may also add matches, see BR-AUTH-2), `/api/v1/admin/**` ADMIN. Roles live in `user_roles`.
- Gap: response shapes of `/stats/*/periods`, `/stats/teams` and `/stats/finals/*` are generic JSON objects in the contract (snake_case keys from the views). Typed schemas are task A-16; until then the keys in the scenarios are the contract.

### Sessions `@BR-SESSION`
- BR-SESSION-1 A session is one Thursday night (about 22:30 to 01:30 Friday, Mexico City time). A match belongs to the session day of its local start time minus 6 hours, so matches after midnight count for Thursday. `played_on` stores that session day. (Implemented by the importer today; screenshot and replay capture must apply the same rule.)

### Player skills `@BR-SKILLS`
- BR-SKILLS-1 Nine skills exist: Fundamentos, Precisión, Vuelo, Demolición, Defensa, Definición, Cazagoleo, Vendepatriotismo, Asistencias (`GET /api/v1/skills`).
- BR-SKILLS-2 A grade is an integer from 0 to 5 given on a date. Grading the same skill on the same date again replaces it; a later date adds history. The current grade is the latest one.
- BR-SKILLS-3 An unknown skill or a grade outside 0..5 is 400. Bots are not graded by convention but the API does not forbid it.

### Player logos `@BR-PLAYER-LOGO`
- BR-PLAYER-LOGO-1 A player has a representative logo that changes over time. Adding a logo of the same kind closes the open one on that day; the old one stays in the history. Periods of one kind never overlap. Image source rules are the same as team logos (asset or link).
- BR-PLAYER-LOGO-2 Import convention for the player logo folder: `<Player>.<ext>` is kind LOGO, `<Player> Bio.<ext>` is LOGO_ALT (confirmed). If a player already has a logo of that kind, the imported file is stored as the older one, ending on an estimated date (random past day in the player's playing range, `dates_estimated`).

### Side tournaments `@BR-TOURNAMENT`
- BR-TOURNAMENT-1 One-day fun tournaments live in the same database but do NOT track stats (formats vary: 1v1, pairs, free for all). They never link to matches.
- BR-TOURNAMENT-2 A tournament has a unique name (case-insensitive), one or more formats (INDIVIDUAL, PAIRS, TEAMS), optional Challonge URL (must be https on challonge.com or a subdomain, else 400), optional organizer (extra name column), free-text rules, optional bracket type (SINGLE_ELIMINATION, DOUBLE_ELIMINATION, ROUND_ROBIN, SWISS, FREE_FOR_ALL, OTHER; unknown is 400), optional free-text summary of what happened, optional date and one optional logo. The logo never changes over time: it is a single value per tournament, given as `logoUrl` or as `logoAssetId` of an uploaded asset (both at once, or an unknown asset, is 400). PUT replaces the whole tournament, so resend the logo to keep it.
- BR-TOURNAMENT-3 Unknown formats are rejected (400); duplicate names are rejected (409).
- BR-TOURNAMENT-4 The podium of a side tournament is entered by hand (`PUT /api/v1/tournaments/{id}/placements`, `GET` the same path): one row per player with place 1, 2 or 3 (a pair or team is listed as its members) and an optional team name. The PUT replaces the whole podium; a place outside 1-3 or an unknown player is rejected (400).
- BR-SESSION-4 `GET /sessions/{date}/awards[?exclude=Name,Name]` gives the night's awards from every match of that night, humans only. Best player = most wins, then most MVPs (ties: most goals, assists, saves, then shots, then name). Worst player = the opposite: fewest wins, then fewest MVPs, among players with at least one loss (a player who only drew is never the worst; with no loss at all on the night `worstPlayer` is null) (ties: fewest goals, assists, saves, then shots, then name). Partners with the same count are ordered by name. `bestPartners` = teammates the best player won most matches with; `worstPartners` = teammates the worst player lost most matches with; each list has up to 3, rank 1 is the "best partner / dragged by the worst" and rank 2 the "third player who shone / who did nothing". `exclude` leaves out non-regular players. 404 when nobody played that day.
- BR-SESSIONS-1 A session is one night (BR-SESSION-1). `GET /api/v1/sessions` lists nights (matches, distinct teams, human players, roscas, finals); `GET /api/v1/sessions/{date}` returns the recap: per-player and per-team numbers, the night's champion with its title count, and the best and worst player (404 when nothing was played, 400 for a bad `bots` value).
- BR-SESSIONS-2 Best of the night = the human with most wins that night (needs at least one MVP; ties by MVPs, then lowest player id); worst = most losses (ties by fewer wins). Each comes with the two teammates they won most matches with that night.
- BR-ERRORS-1 A client mistake is a 4xx, never a 500: malformed JSON or a bad field 400, wrong content type 415, unknown id or route 404, wrong method 405. Reading names, logos or a rivalry of an unknown team or player is 404. Every error body is an RFC 9457 problem document (`application/problem+json` with type, title, status, detail, instance); validation errors add `errors: [{field, message}]`; an unexpected error is a generic 500 that never leaks details.
- BR-ERRORS-2 `GET /matches` with `from` after `to` is 400. Page size is capped at 100 (a larger `size` is answered with 100); `size` below 1 or `page` below 0 is 400.
- BR-H2H-1 Head to head: `GET /api/v1/stats/head-to-head/teams?team1&team2[&date]` and `.../players?player1&player2[&date]` count the matches, wins, draws, goals, roscas of each side and the most frequent score, always read first - second. Players count only matches where they were on opposite sides.
- BR-STREAK-1 `GET /api/v1/stats/players/streaks`: the current run of weekly championship results that ends at the player's latest championship week (win streak or loss streak), weeks a player did not take part in are skipped (view `v_player_championship_weekly`).
- BR-DATES-1 Every name or logo date nobody tracked is an estimate and says so (`datesEstimated`). `PUT /api/v1/teams/{id}/names/{nameId}`, `PUT /api/v1/teams/{id}/logos/{logoId}` and `PUT /api/v1/players/{id}/logos/{logoId}` replace `validFrom`/`validTo`; dates sent without `datesEstimated: true` are stored as real. `validTo` must be after `validFrom` (400), an unknown row is 404, overlapping dates are 409.
- BR-DATES-2 `GET /api/v1/estimated-dates` lists every estimate left (team names, team logos, player logos, tournaments) so they can be worked through.
- BR-TOURNAMENT-5 `heldOn` may be an estimate: `heldOnEstimated` is true when the date is a placeholder and false (the default) when someone supplied it; saving a tournament without the flag marks the date as real.

### Records `@BR-RECORDS`
- BR-RECORDS-1 Every record has a source: `DERIVED` (computed from match data), `NEEDS_DEFINITION` (data exists, the rule is ambiguous) or `NEEDS_DATA` (not captured today: collisions, demolitions, ping, match length, goal speed).
- BR-RECORDS-2 A derived record lists its current holders (ties give several) over humans only; bots never hold records.
- BR-RECORDS-3 Hand-entered claims can be added to any record and are kept as history. For derived records they are the old claim to compare with; for the other two sources they are the only value.
- BR-RECORDS-4 "In a session" means per session day (BR-SESSION-1). "Goles 2x2/3x3/4x4" are total goals of both teams in one match of that mode (the per-team scores stay stored; the total is derived).
- BR-RECORDS-5 "Si si ya te vimos" is the LOWEST number of wins (at least 1) a player had in one session day, awarded to the player whatever the team; ties give several holders (the record is `lowest_wins`: the smallest value ranks first). "Caliente" is the older name of "Señor de las roscas": a record can have several names (`record_aliases`, returned as `aliases`), and claims can be posted under any of them. "Cruz Azul" (most second places) and "Tournament Champion" (most first places) are counted from side-tournament podiums (BR-TOURNAMENT-4), not from match stats, so they stay empty until podiums are entered.
- BR-RECORDS-6 Records whose source is NEEDS_DATA (the data is not on the end screen: collisions, demolitions, ping, goal speed, match length...) keep their hand-entered claim as the standing value until the data can be captured and computed; the group treats those claims as true. A computed holder, when it exists, is the current value and the old claims stay as history.

### Team members and history `@BR-TEAM-MEMBERS`
- BR-TEAM-MEMBERS-1 Rosters normally derive from matches. A team known only from outside the match data (a sheet) declares its members with `PUT /teams/{id}/members`; bots cannot be members (400).
- BR-TEAMS-5 Logo kinds are `LOGO`, `SCENE` and the alternates `LOGO_ALT`, `SCENE_ALT` (a team's second logo or scene). Only `LOGO` and `SCENE` count in `logo-gaps`. A former name is a closed name period; legacy rename dates are placeholders until someone supplies the real ones.

### Imported history `@BR-INGEST`
- BR-INGEST-8 Matches rebuilt from the SQL Server backup have source `LEGACY_SQLSERVER`: sides come from team order and points and shots are stored as 0 because the backup does not have them. Only sessions or matches the SQLite data lacks are imported.

### Health `@BR-HEALTH`
- BR-HEALTH-1 `GET /actuator/health` (no login) answers `{"status":"UP"}` without component details; `/actuator/health/liveness` says the process is alive, `/actuator/health/readiness` says it can serve (the database answers). Nothing else of the actuator is exposed. Compose uses readiness as the backend healthcheck and starts the bot only when the backend is healthy.

## 4. Configuration contract
Any implementation reads the same environment variables so deployment files stay identical:

| Variable | Meaning |
|---|---|
| `SPRING_DATASOURCE_*` today; target names: `DB_URL`, `DB_USER`, `DB_PASSWORD` | database connection (task to rename once a second implementation exists) |
| `APP_AUTH_ENABLED` | `false` (default) or `true` |
| `APP_ASSETS_PROVIDER` | provider for new uploads: `LOCAL` or `S3` |
| `APP_UPLOAD_DIR` | folder for the `LOCAL` provider |
| `APP_ASSETS_S3_BUCKET`, `APP_ASSETS_S3_BASE_URL` | settings for the `S3` provider, which is a placeholder today (`S3AssetStorage` is not implemented yet) |
| `APP_ASSETS_MAX_BYTES` | largest accepted upload (default 10485760) |
| `APP_SCREENSHOT_MODE` | `STORE_ONLY` (default) or `READ_AND_STORE` |
| `APP_SCREENSHOT_READER` | engine for `READ_AND_STORE` (`NONE` until one is installed) |

Port 8080, base path `/api/v1`, OpenAPI document at `/v3/api-docs`.

## 5. Keeping the blueprint alive
- CI (`.github/workflows/conformance.yml`) builds the reference implementation, applies the migrations, runs the conformance suite and the OpenAPI drift check on every PR and on `main`. Red CI means code and blueprint disagree.
- A change in behaviour is made in this order: scenario (fails) -> implementation -> contract export -> this document if a rule changed. The PR template has the checklist.
- Schema changes are new migrations in `db/migrations` (never edit applied ones). `V1` was edited in place while no shared database existed; it is now frozen and every change is a new numbered file (V17 is the latest).
- Every bug found by a user gets a scenario first.

## 6. Roadmap hooks (not implemented)
- **Replay-file stats (version 10)**: possession time, idle time, air goals, boost, etc. Planned shape: a 1:1 side table `match_player_replay_stats (match_id, player_id, ...)` filled by a replay-source adapter through the existing ingestion port (`externalMatchId` already dedupes). Classic stats stay the system of record; replay stats only add. No schema or API change is needed before then.

## 7. Design options for later
- **More logic in the database** (e.g. a `fn_ingest_match(jsonb)` that validates, resolves teams and crowns): shrinks section 3 to almost nothing and makes a new implementation mostly HTTP plumbing, at the cost of SQL-heavy code. **Decided: no** (ADR 0003, no logic in the database). Kept here as history. See ADR 0002.
- **Second reference implementation** (e.g. FastAPI or .NET) in CI, to prove the claim continuously. Cheap once the suite is green on one.
- **Contract tests for the frontend** against a mock server generated from `spec/openapi.json`.
