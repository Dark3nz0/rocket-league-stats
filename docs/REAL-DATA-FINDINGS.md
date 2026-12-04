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

## Cross-check with the hand-kept sheets
- **Championships:** the sheet lists 92 titles, the old table had 79. The 14 newest titles (13 Aug to 26 Nov 2026) were never entered, plus 2 older ones (31/12/2024 cluster, 08/05/2025). The importer now applies a champions list (`--champions-file`, sheet wins): it moves dates, creates the missing rows from that night's final (naming the winning team if it has no name) and reports rows the sheet does not list (2 kept: one Betozz and one Kizuna title).
- **Session day:** the weekly finals fell on Fridays because the sessions run past midnight. The importer now uses local time minus 6 hours as the session day (BR-SESSION-1).
- **Spelling variants** of six team names are merged using an optional `team_name_fixes` section of the hint file.
- **Rosters:** 71 of 74 comparable teams have the same human lineup in the sheet and the matches; the other three differ only by a bot column or one player (to confirm).
- **Lineup labels** ("Rafa Marino Hugo") used as team names are imported as unnamed teams (Q18 answered): 183 teams in total, 94 with a name.
- **2025-10-30:** crowned Aerial Power (Marino and Mayin, which beat the other side 3-0); added to the champions list by hand.
- **2026-11-12:** confirmed as a final; Cirujanos AC (Pepe, Marino, Mayin, Ozz) beat Los Miserables 3-0 and is crowned, its first title (added by hand with the session date, the sheet had no entry).
- **Record sheet:** the computed holders differ from the old sheet for every derived record because the sheet is older (new data broke most records) and for Cruz Azul and Tournament Champion because the meaning differs (Q19).
