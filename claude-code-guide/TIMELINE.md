# Timeline and milestones

## Phases
```mermaid
timeline
    title Rocket League stats: from spreadsheet to normalized system
    2026-11-27 : Repository created : CODEOWNERS and ruleset experiments
    2026-12-03 : Planning docs merged : CI notifier (PR 3, 4)
    2026-12-04 morning : One prompt asks for a plan : Backend scaffold, 3NF PostgreSQL schema, SQLite ETL (PR 5)
    2026-12-04 midday : Rules clarified (finals, rosca, skills) : Conventions and Docker setup (PR 7, 8)
    2026-12-04 afternoon : Real data loaded and reconciled : Records, logos, SQL Server gap (PR 8)
    2026-12-04 evening : Side tournaments and player logos (PR 9) : Docs reviewed against the DB (PR 10, 11)
    2026-12-07 : ER diagram generated from SQL (PR 12) : Remote Control and projects explained
    2026-12-08 : Pending decisions answered : Bots, records, podiums, data fixes, estimated dates (PR 13 to 17)
    2026-12-08 late : No logic in the DB, app audit, RFC 9457, soft delete, aliases, filters, screenshots config : Migrations V7 to V11 (PR 19 to 28)
    2026-12-09 : Tournament sheet, corrected SQL Server backup, tokens and roles, drafts before the photo : Discord bot design (PR 32 to 47)
    2026-12-10 : Bot tests and auth-on suite in CI, bot i18n, bot refinements, one-command runbook script : Reusable playbook and templates (PR 48 to 55)
```

## The conversation loop (repeated all along)
```mermaid
flowchart LR
    A[User states a goal or a rule] --> B{Clear enough?}
    B -- no --> C[Claude lists options plus a recommendation]
    C --> D[User answers in short batches]
    D --> B
    B -- yes --> E[Claude edits code, SQL and docs on a branch]
    E --> F[Run checks: conformance suite, DB counts, OpenAPI drift]
    F -- fails --> E
    F -- passes --> G[Commit and PR with a summary]
    G --> H[CI: conformance]
    H --> I[User says merge]
    I --> J[Task list and docs updated]
    J --> A
```

## Where the work flowed
```mermaid
flowchart TD
    P[Plan: TASKS, ROADMAP, BLUEPRINT] --> S[Schema V1: 3NF, views, audit log]
    S --> E[ETL: SQLite to PostgreSQL]
    E --> R[Real data: backup gap, skills, records, logos]
    R --> T[Tournaments and player logos]
    T --> D1[Docs checked against the database]
    D1 --> V[Schema V2 to V17: bot names, podiums, estimated dates, no DB logic, app audit, soft delete, aliases, drafts, roles]
    V --> F[Data fixes and decisions DQ-1 to DQ-4]
    F --> B[Discord bot v1, roles and tokens, bot tests in CI]
    B --> G[Runbook script and the reusable playbook]
    G --> N[Next: real-photo reader, frontend]
```

## Milestones and what was asked
| Date | Ask (short) | What Claude did | PR |
|---|---|---|---|
| 12-03 | Planning notes and a CI notifier | merged docs and a workflow that posts PRs to Discord | 3, 4 |
| 12-04 | "Turn the spreadsheet into a normalized DB and a phased system; give me a plan and ask what I forgot" | task plan, ADRs, Spring Boot scaffold, 3NF schema with views and audit, SQLite ETL, OpenAPI export, behave conformance suite | 5 |
| 12-04 | Commit message conventions, Docker/Colima setup, code owners | docs, compose stack (Postgres, backup sidecar, backend), repo rules | 7, 8 |
| 12-04 | Clarify rules: finals, rosca, skills, teams without names | fixed the rosca definition in SQL and tests, new skills model, unnamed teams identified by roster | 8 |
| 12-04 | Load the real data; fill gaps from a SQL Server backup | ETL runs, reconciliation, 1,320 matches and 97 championships loaded, issue list kept | 8 |
| 12-04 | Side tournaments (no stats) and player logos from Drive | tournaments schema, API, importers, tests | 9 |
| 12-04 | "Double check all docs reflect the current state" | read-only review, then fixes; counts recounted against the DB | 10, 11 |
| 12-07 | "Do we have an ER diagram?" | script that builds a Mermaid ER diagram from the migrations | 12 |
| 12-08 | "List the pending items with options" | decision table; user answered; bot names seeded | 13 |
| 12-08 | Define the unclear records | tournament podiums, record aliases, lowest-wins record, team merge script | 14 |
| 12-08 | Fix duplicate and corrupt rows | hand corrections with a script, DQ-1 and DQ-3 closed | 15 |
| 12-08 | "Bring back the lost bot stats; bots get their own dashboard later" | bot on both sides (V4), Samara and Centice restored | 16 |
| 12-08 | "Assume a random past date for unknown dates" | estimated-date flags (V5) and reproducible random dates | 17 |
| 12-08 | "Document how this went; document the contract" | this folder and `docs/API.md` | 18 |
| 12-08 | "Port the stored procedures; no logic in the database, no lock-in" | ADR 0003, 28 procedures mapped, session recap, head to head, current streaks as views plus code | 20 |
| 12-08 | "Audit written by the app, trails of where calls come from, security review" | V8/V9, `X-Actor`, `GET /admin/audit`, SEC-1..7 pending list | 24 |
| 12-08 | "Errors should follow the standard; cap page size" | RFC 9457, `size` max 100, from>to is 400 | 26-27 |
| 12-08 | "Finish API items: no hard deletes, aliases, filters, screenshot storage" | V10 soft delete, V11 aliases, match edit/restore, filters, asset config | 28 |
| 12-08 | "Side tournaments have one logo and a Challonge page with type and what happened" | V12 bracket type and summary, `logoAssetId`, Challonge link check | 29 |
| 12-08 | "Manual capture is slow; the owner is not on PC; the group uses Discord" | V13 persistent drafts, reader strategy with a Claude vision engine, tasks C-6 to C-9 (Discord bot, mobile page) | 30 |
| 12-08 | "Merge, then keep the roster flexible: people arrive late and leave early" | task C-10 (here-now list in the phone page) | 31 |
| 12-09 | "Here is the tournament sheet and the winners" | 25 podiums, Challonge links, rules and dates loaded through the API; Cruz Azul and Tournament Champion recomputed; test data removed from the live database | 32 |
| 12-09 | "Run the conformance suite on a throwaway database" | `docker-compose.test.yml` and `conformance/run_isolated.sh`; placeholder name and logo dates made consistent with match history | 33 |
| 12-09 | "Fixed SQL Server backup arrived (colors and finals); fill what is pending" | restored next to the old one, 4 matches without stats filled, 2026-01-15 final fixed (Terapia de choque), notes cleaned, every estimated date accepted as real | 37, 38 |
| 12-09 | "Prepare the Discord bot: credential, commands, roles" | service, read-only and capture tokens (CAPTURER role, V15), drafts before the photo (V14), team lookup, matchup and team profile endpoints, command reference in Spanish, Stats API findings | 39-44 |
| 12-09 | "Pictures for the roadmap and the architecture" | `docs/VISUAL-OVERVIEW.md` (Mermaid) | 40 |
| 12-09 | "Bot v1: connect it, enable auth locally, start it" | admin token and `scripts/api.sh`; whole suite passes with auth on; Discord bot v1 (typed-first flow, photo, mazapan, previa, finales, historial, duelo, undo) | 45-47 |
| 12-09 | "Which tests do we need beyond conformance?" | bot unit tests and an auth-on conformance run as CI jobs, bot texts moved to es/en catalogs, `bot-tests` made a required check | 48 |
| 12-10 | "Refine `!ayuda`, send both teams in one line, mazapan from the score, `!ver` shows MVP and roscas" | help table (one command per line), `!equipos`, `!mz` without arguments, richer `!ver` | 49 |
| 12-10 | "A script to start everything on Thursday, with start/stop/restart and what else is common" | `scripts/session.sh` with start, stop, restart, status, logs, doctor, update, backup, rebuild, reset-bot, open, autostart | 50, 51 |
| 12-10 | "Can the guide be shared with another team? Split it" | `PLAYBOOK.md`, `templates/`, README as index (no skill yet) | 52 |
| 12-10 | "Update the guide timeline; add a first-week walkthrough" | timeline refresh and playbook first-week table | 53 |
| 12-10 | "Sweep the docs after the bot, CI and runbook work" | docs checked against code | 54 |
| 12-10 | "Super rosca should ignore points" | V16: super rosca is decided by the score only (a match where goals, assists, saves and shots are all 0 still counts) | 55 |
| 12-08 | "How are estimated dates managed?" (found a gap) | `datesEstimated` on names and logos, PUT endpoints, `/estimated-dates` worklist | 19 |

## What the numbers looked like at the end of the second week
- 52 merged pull requests (numbers go to 55; some were closed unmerged), 17 Flyway migrations, 228 conformance scenarios (210 with auth off, 18 more that need auth on), 51 bot unit tests, about 1,320 matches loaded.
- Open on purpose: the screenshot reader (C-3, C-5), the frontend (one responsive web app, ADR 0004), missing legacy screenshot files (DQ-2), the Rocket League Stats API bridge (future).
