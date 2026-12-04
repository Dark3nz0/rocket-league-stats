# Real data findings (legacy `rocket_ia.db`)

Aggregates only, no personal names. Produced with `migration/profile_sqlite.py` plus ad-hoc checks.

## What is in it
- 1272 matches; 79 championships rows (73 matches flagged as final); about 12 distinct human names and 36 distinct bot names (293 bot rows).
- `players` JSON keys: assists, goals, isBot, isMVP, name, ownGoals, saves, score, shots, team ('blue'/'orange').
- `myStats` has the same stats but no name: the ETL needs `--me`.

## Things the ETL must handle
| Finding | Consequence |
|---|---|
| Legacy ids are epoch milliseconds (about 1.79e12) | `legacy_sqlite_id` columns are INT and overflow: new migration `V2` changing them to BIGINT (V1 is applied, never edit it) |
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
