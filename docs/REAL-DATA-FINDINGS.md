# Real data findings (legacy `rocket_ia.db`)

Aggregates only, no personal names. Produced with `migration/profile_sqlite.py` plus ad-hoc checks.

## What is in it
- 1272 matches; 79 championships rows (73 matches flagged as final); about 12 distinct human names and 36 distinct bot names (293 bot rows).
- `players` JSON keys: assists, goals, isBot, isMVP, name, ownGoals, saves, score, shots, team ('blue'/'orange').
- `myStats` has the same stats but no name: the ETL needs `--me`.

## Things the ETL must handle
| Finding | Consequence |
|---|---|
| Legacy ids are epoch milliseconds (about 1.79e12) | `legacy_sqlite_id` was INT: changed to BIGINT directly in V1 (a V2 ALTER fails because views depend on the column; no shared DB existed yet) |
| JSON keys are `isBot` and `isMVP` | ETL read `bot` / `mvp`: fix |
| Team name `NoName (New team)` | placeholder for unnamed team: treat as no name |
| Dates are ISO UTC and fall on Fridays between 00:00 and 07:00 UTC | sessions are Thursday evening local time: convert with a configured timezone (Q3) |
| 4 matches with empty players list | reported as NO_PLAYER_STATS issue |
| 1 row with NULL outcome | reported as issue |
| 70 matches without MVP, 2 with two | informational |
| 79 championships rows vs 73 flagged finals | Q15: is `isChampionship` the same as la final final? |
| Team score is not always goals + opponent own goals (371 of 1272 differ) | do not derive score from player rows; keep the match score as the source |
| A human name also appears as a bot name | bots are identified by the `isBot` flag, not by name |
| `outcome` relative to "me" could not be confirmed from stats matching | needs Q4 answer before trusting it |

## Dry run result (after ETL fixes)
Fresh Docker DB, `--me <owner> --dry-run`: 1276 matches, 79 championships, 8240 player rows, 110 team sides identified by roster only. Issues: 234 LEGACY_IMAGE_NOT_URL, 16 FINAL_WITHOUT_CHAMPIONSHIP, 12 DUPLICATE_PLAYER_CONFLICT, 4 NO_PLAYER_STATS, 1 MULTIPLE_MVP.

Reconciliation against the old summary tables: every player has more matches and wins in the migrated data than in the old summaries (the summaries are stale), and the legacy `roscas` are 2-3x higher than the derived team rosca (0 goals for the team). The old definition is probably per player (player with 0 goals): decide which one the dashboards use (Q2).

The optional alias/bot hint file `legacy/data/names_hint.json` (git-ignored, `--names-file`) only cleans spellings during import. The database is the source of truth for names, logos and rosters.
