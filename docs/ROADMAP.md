# Roadmap

What is planned, in what order, and what is **deliberately not being done now**. Task-level detail lives in
[TASKS.md](TASKS.md) (ids in brackets); how things work today is in [SYSTEM-OVERVIEW.md](SYSTEM-OVERVIEW.md);
what must never change is in [BLUEPRINT.md](BLUEPRINT.md).

The picture version (architecture, capture flow, roadmap graph) is in [VISUAL-OVERVIEW.md](VISUAL-OVERVIEW.md).

Guiding rules
- The PostgreSQL schema and the REST contract are fixed; everything else may be replaced (ADR 0001).
- Every future feature must fit behind an existing seam (ingestion port, asset storage, auth tables, SQL views) so none of the items below forces a redesign.
- Dates are intentionally absent: order and dependencies matter, not calendar promises.

## Horizon 0 - Done: foundation and real data (PRs #5, #8, #9)
Normalized schema, views for every metric, REST API, finals and crowning, unnamed teams, bots, team name and logo history, asset storage abstraction, audit log, OpenAPI contract, 228 BDD conformance scenarios, CI workflow. The real history is imported from three sources (SQLite, champions sheet, SQL Server backup) with skills, records, player and team logos, former team names and side tournaments (no stats).

Still open from this horizon
- Legacy screenshot files: 7 of 234 paths still have no file [DQ-2]
- Done since: tournament sheet loaded (podiums, dates, links), CI conformance check required on `main`, bot names seeded, stored procedures ported, conformance runs on a throwaway stack

## Horizon 1 - Next: make it usable every Thursday
Goal: stop using the spreadsheet.
- Web dashboards: leaderboard, player profile, team page, finals board, Thursday recap, match review [F-1 to F-7]
- Fast manual entry form with roster preload, crowning dialog, "was ahead" checkbox, bot toggle [F-4, F-8, L-7]
- API editing is done (match edit/soft delete/restore, player edit and merge, aliases, filters, championships list); typed stats responses are left [A-16]
- Match screenshots uploaded and shown in the review feed [A-12, F-5]
- Close the gaps listed in BLUEPRINT; the conformance suite already runs against a real database, so Testcontainers is not needed [A-2 closed, BP-3]
- Backups verified by an actual restore drill [L-3]

## Horizon 2 - Later: faster capture
Goal: entering a night of matches takes minutes.
- Screenshot queue: upload end-of-match screens, extract names and stats, one-click approval into the same ingestion rules [C-1 to C-5]
  - Done: persistent drafts and a configurable reader strategy (no vendor lock-in; `CLAUDE_VISION` is the first engine, others plug in as another `ScreenshotReader`) [C-1, C-2]
  - Done for the bot: drafts before the photo, team lookup, matchup and team profile endpoints, service / read-only / capture tokens with a CAPTURER role, command reference in [discord-bot/COMMANDS.md](discord-bot/COMMANDS.md) [C-8, C-11 to C-14]
  - Done: Discord bot v1 in `bot/` [C-6] with Spanish replies (English optional, `BOT_LANG=en`), unit tests and a conformance run with auth on in CI, and `scripts/session.sh` to start, check, back up and restart the whole stack on Thursday night. Next: try the reader on real screenshots and build an accuracy test set [C-3, C-5]; phone-first mobile page with easy roster changes for people who arrive late or leave early [C-7, C-10]
  - The player who owns the first system is not on a PC, so BakkesMod and replay tools are out for now; screenshot capture from the console plus chat or phone entry is the path
- Custom "assumption" metrics the group wants (definitions to be provided; implemented as SQL views, no schema churn) [A-10, Q7]
- Richer dashboards on the data already stored: head-to-head records, rivalry of the month, most dramatic match, season and quarter reports
- Audit history viewer for maintainers [A-15]

## Horizon 3 - Later still: access and hosting
- Login and roles: ADMIN / EDITOR / VIEWER. Role tables, rules and shared service / read-only / capture tokens (off by default, `APP_AUTH_ENABLED`) already work and the suite passes with auth on; missing piece is JWT login and user admin [L-2, BP-9]
- Move beyond one Mac: Raspberry Pi or a cloud host. Images are multi-arch, configuration is by environment variables; needs a deployment guide and off-machine backups [L-4, Q11]
- Object storage (S3-compatible) for images; migration between storage backends already exists [AS-3]
- Rename configuration variables to implementation-neutral names [BP-6]

## Horizon 4 - Distant: automatic capture and other clients
- Rocket League Stats API (local socket on the PC that runs the game): a small bridge turns each finished match into one `POST /matches`; it can also compute the mazapan and fill most NEEDS_DATA records (demolitions, goal speed, match length), not ping; feasibility and gaps in [integrations/ROCKET-LEAGUE-STATS-API.md](integrations/ROCKET-LEAGUE-STATS-API.md) [L-8]
- The eight NEEDS_DATA records (replay-only stats such as ping, demolitions, goal speed) wait for this horizon; their hand-entered claims stand until then. Replay-driven capture through the same ingestion port: BakkesMod plugin and/or Ballchasing polling, deduplicated by `externalMatchId` [L-1]
- Native mobile app against the published OpenAPI contract, far future [L-5]. The phone-sized capture and dashboards are the same web app, not a separate product (ADR 0004)
- Fair-team suggestions for the next Thursday, share cards for the group chat

## Version 10 - Far future (not planned, only kept possible)
- Full replay-file statistics: possession time, idle time, air goals, boost, demos and the rest of what a replay exposes. Planned shape: a side table per player per match fed by a replay adapter; classic stats remain the system of record, so nothing needs to change before then [L-6]

## Portability track (runs in parallel, low priority until the product is stable)
- Prove the blueprint: a second minimal implementation (e.g. FastAPI or .NET) that passes the whole conformance suite in CI [BP-7]
- Decided (ADR 0003): no stored procedures or functions in the database; views plus application code. Done, except the exclusion constraints kept on purpose [DB-1]
- Frontend client always generated from `spec/openapi.json`, never from backend code [BP-8]

## Data needed for the records the system cannot compute yet
Collisions per session, demolitions per match, times demolished, ping, match duration and goal speed are not on the end screen. They need the replay file (BakkesMod / Ballchasing, version 10) or an extra entry field: match duration is the cheapest one to add. Until then those records are entered by hand (`POST /records/{code}/claims`).

## Bots
- Tracked as individuals today, never part of a team, hidden from rankings by default (`bots=INCLUDE|ONLY` to show them).
- Bots have fixed names. Names are kept in a registry (`known_bot_names`); anything created with a registered name becomes a bot automatically.
- The list was provided and is seeded by `V2__seed_known_bot_names.sql` [L-9]. More names can be added with `POST /api/v1/admin/bots` or the migration option `--bot-names-file`.

## Explicitly not now
- Replay-file statistics (version 10)
- Native mobile app, public hosting, multi-tenant or multi-group support
- Real-time or live-match tracking
- Rewriting the backend in another language (only the ability to do so is protected)
- Rankings or ratings systems (Elo and similar); the data supports them later as views

## How this document is kept honest
The charts of how far the project is are in [PROGRESS.md](PROGRESS.md); refresh them with `python3 scripts/progress.py` after changing statuses in TASKS.md. Each horizon item points to task ids; when a task changes status in TASKS.md, move the item here. Anything new that is requested but not scheduled goes into "Explicitly not now" or "Version 10" instead of being lost in chat.
