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
| Dates are ISO UTC and fall on Fridays between 00:00 and 07:00 UTC | sessions run past midnight: the session day is the local time minus 6 hours (BR-SESSION-1, Q3 answered) |
| 4 matches with empty players list | reported as NO_PLAYER_STATS issue |
| 1 row with NULL outcome | reported as issue |
| 70 matches without MVP, 2 with two | informational |
| 79 championships rows vs 73 flagged finals | Q15 answered: the flag is the final; titles are reconciled with the sheet and the SQL Server backup (below) |
| Team score is not always goals + opponent own goals (371 of 1272 differ) | do not derive score from player rows; keep the match score as the source |
| A human name also appears as a bot name | bots are identified by the `isBot` flag, not by name |
| `outcome` relative to "me" could not be confirmed from stats matching | needs Q4 answer before trusting it |

## Dry run result (after ETL fixes)
Fresh Docker DB, `--me <owner> --dry-run`: 1276 matches, 79 championships, 8240 player rows, 110 team sides identified by roster only. Issues: 234 LEGACY_IMAGE_NOT_URL, 16 FINAL_WITHOUT_CHAMPIONSHIP, 12 DUPLICATE_PLAYER_CONFLICT, 4 NO_PLAYER_STATS, 1 MULTIPLE_MVP.

Full load (`migration/load_all.sh`, December 2026): 1276 SQLite matches plus 44 lightweight matches from the backup, 97 championships, 254 issues listed in `etl_issues.csv` (234 screenshot paths that are not URLs, 12 duplicate-player conflicts, 4 matches without player stats, 1 with two MVPs, 2 kept titles missing from the sheet, 1 sheet title without a final), 190 teams (104 named), 11 human and 35 bot players, 8457 player rows. The counts above are the first dry run. Database on 2026-12-09, after later edits: 1320 matches, 96 championships, 217 teams (103 named), 12 human and 35 bot players, 8509 player rows.

Reconciliation against the old summary tables: every player has more matches and wins in the migrated data than in the old summaries (the summaries are stale), and the legacy `roscas` are 2-3x higher than the derived team rosca (0 goals for the team). The old definition is probably per player (player with 0 goals): decided in Q2: rosca is the team finishing with 0 goals (BR-METRICS-2), tracked for the team and each player on it.

The optional alias/bot hint file `legacy/data/names_hint.json` (git-ignored, `--names-file`) only cleans spellings during import. The database is the source of truth for names, logos and rosters.

## Cross-check with the hand-kept sheets
- **Championships:** (the SQL Server backup below later showed the sheet is the outlier on a few dates; the paragraph keeps the first reading) the sheet lists 92 titles, the old table had 79. The 14 newest titles (13 Aug to 26 Nov 2026) were never entered, plus 2 older ones (31/12/2024 cluster, 08/05/2025). The importer now applies a champions list (`--champions-file`, sheet wins): it moves dates, creates the missing rows from that night's final (naming the winning team if it has no name) and reports rows the sheet does not list (2 kept: one Betozz and one Kizuna title).
- **Session day:** the weekly finals fell on Fridays because the sessions run past midnight. The importer now uses local time minus 6 hours as the session day (BR-SESSION-1).
- **Spelling variants** of six team names are merged using an optional `team_name_fixes` section of the hint file.
- **Rosters:** 71 of 74 comparable teams have the same human lineup in the sheet and the matches; the other three differ only by a bot column or one player (to confirm).
- **Lineup labels** ("Rafa Marino Hugo") used as team names are imported as unnamed teams (Q18 answered): 183 teams in total, 94 with a name in the first dry run (190 and 104 after the full load).
- **2025-10-30:** crowned Aerial Power (Marino and Mayin, which beat the other side 3-0); added to the champions list by hand.
- **2026-11-12:** confirmed as a final; Cirujanos AC (Pepe, Marino, Mayin, Ozz) beat Los Miserables 3-0 and is crowned, its first title (added by hand with the session date, the sheet had no entry).
- **Record sheet:** the computed holders differ from the old sheet for every derived record because the sheet is older (new data broke most records) and Cruz Azul / Tournament Champion are empty until side-tournament podiums are entered (Q19, TN-5).

## Third source: SQL Server backup `backuptournament20261204` (another project, up to 2026-12-03)
Restored for analysis only (see `legacy/README.md`). Tables: `Player` (8544 rows: per player per match with win, loss, MVP, donut, goals, assists, saves, own goals, no shots or score), `Team` (2636 rows), `Champions` (95), `TeamCat` (202 teams), `TeamMembers`, `PlayerCat` (15 players, two of them bots). 28 stored procedures (dashboards: streaks, totals by year, duels, comparisons) are saved in `legacy/sql/tournament_stored_procedures.sql`.
- **Champions:** it agrees with SQLite on 29/12, 30/12 and 31/12/2024 (three different champions on three days), on 2025-10-02 (Los Betozz) and on 2025-12-18 (Kizuna): the sheet was outdated or wrong there, and there is no Betozz title on 08/05/2025 in either database. It has one champion SQLite lacks: Chivozz Malditozz on 2026-12-03 (a session after the SQLite file ends). For 2026-11-12 it names an unnamed team with the roster Marino, Ozz, Pp, Mayin = Cirujanos AC. It has no champion on 2025-10-30 (kept as decided by hand).
- **Team names:** its spellings equal the SQLite ones (KraneOzz, OzzFrotadita de Peluche, Rocket Toons, Los Pitolisos, Federativos, El Clan de Polvora Mojada), so those are the database spellings; the sheet spellings are only mapped to them. Its unnamed teams also use lineup labels ("Marino Ozz Pp Mayin"), and `TeamCat.Activo` marks 92 of 202 teams active.
- **History before SQLite:** it has 22 sessions from 2024-12-29 to 2025-05-15 that SQLite lacks, but only the players of each champion team (3-4 rows per night): no matches.
- **Player rows differ from SQLite:** over the common sessions, 333 (session, player) pairs agree and 153 differ; the SQL Server file has 285 more player-match rows (for example 16 vs 15 matches on 2025-09-25) while SQLite has the shots and the score. About half of the sessions differ. It also has the whole session of 2026-12-03 (about 109 player rows), not in the SQLite file.
- **Merged (Q21 answered):** its rows have no match number, but `Player.TeamId` rebuilds the matches exactly. The gap was imported as lightweight matches (see the gap import section).

## Team logos from the Google Drive folder
`migration/import_team_logos.py` reads the folder listing and registers each file as a URL asset: `<team>[ Alterno|Alt]_logo` is the soccer-style LOGO, `_represent` is the SCENE, and the alternate versions are stored as `LOGO_ALT` / `SCENE_ALT`. 173 files for 87 teams: 125 were attached to existing teams, 4 were a second file of a kind already present, and 44 belong to teams that never appear in the matches or are spelled differently (for example ChivaAlada, Microbuseeros, Equipo Mazapan, Vendpatrias del America, Raze Power Dream, Federativos Valores). The 234 "image path is not a URL" issues are match screenshots under `/uploads/` of the old app, not in that folder; they stay as local assets until the files are found.

## Gap import from the SQL Server backup
`Player.TeamId` points at the team row of that match, so matches can be rebuilt exactly (team rows share `Match` within a night). Aligning every backup match with the database by goals and humans: 1274 matches align, 3 human player rows were missing from existing matches (added), and 44 matches are missing and were created as lightweight matches (sides by order, points and shots 0, source `LEGACY_SQLSERVER`, marked in `notes`): 4 from nights where SQLite lost a match, 16 from the session of 2026-12-03, the rest the final of early nights (Dec 2024 to May 2025) that only exist in the backup. 22 of those finals were linked to their championship and the champion of 2026-12-03 (Chivozz Malditozz) was added. Caveats: lightweight matches have no points or shots, so their super rosca is judged on goals, assists and saves only; their ids are later than the rest, so streaks inside those nights may be ordered slightly differently.
- **Corrected backup 20261209:** the owners fixed the export. Same row counts and data, plus `Team.Color` (`A` blue, `N` orange), `Team.Final` (1 on the session final) and `PlayerCat.ShortCode`. In the earlier export 237 `Player` rows (71 team-nights) held the `TeamCat` id in `TeamId` instead of the `Team.Id`; they resolve by catalog id plus date, and the goals per side then equal the match scores. Consequences: (1) the four matches without stats (381, 455, 456, 463) were filled from it (mode from the bigger side, missing players as random bots, points and shots 0); (2) the 2026-01-15 final is Kizuna 1-3 Terapia de choque (match 14 of that night), so match 1299 became the final and carries Terapia's championship, and match 499 (1-8) is no longer a final; (3) the stale "sides unknown" notes of the lightweight matches were rewritten: Color confirms the stored sides. The database keeps no color column: `match_player_stats.side` and `matches.blue_*/orange_*` (BLUE = `A`, ORANGE = `N`) carry it.
- **2025-10-30 double-checked in the backup:** match 8 of that night is Aerial Power 3-0 Aguadores (Marino and Mayin against Krane, Ozz and Hugo), the last match, and the backup has no champion row for it either (it lists none between 2025-10-16 and 2025-11-06). It stays crowned by hand decision.
- **Former names:** six pairs from the sheet were loaded with placeholder rename dates (Q23); the Clamidia pair was skipped because the database has no team with exactly that name.

## Names, logos and teams from your answers
- **Former names** (placeholder dates, `apply_former_names.py`): Therians (was Apaticos Decidiosos), Bombarderos Capibaras (Chimeneas), Pitolisos (Thunderdragons), Mal de Ojo (Lenguas de Seda), La Chiva Alada (Alegria), Tilin Mazapan (Equipo Mazapan), Venados FC (was Venaditos) and Los Sobadores de Cacahuate (was Los Sobadores; the backup spells it with "Los"). Clamidia Hermafrodita absorbed the team Capibaras Hechizadas (merged; the date is the day after its last match). Renames of teams that stopped playing use a date after their last match.
- **Teams on paper** (`create_declared_teams.py`, table `team_members`): Los Borbotones, Los Guzman, Los Inmortales, Mujerzuelas, Ramones, Vetabeles and LuckyHunters, with the members from the roster sheet. In the backup, Los Guzman, Los Inmortales, Mujerzuelas and Ramones exist with the same members and no matches; Los Borbotones, Vetabeles and LuckyHunters are not in it. Terremotos del Istmo (21 matches) and Maestrozz Mazapanerozz (20) do have stats there and got their names from it, as did Donas Prietas (15, a new name).
- **Logos:** all 173 files of the first import are attached (175 team logo rows today: two more were added by hand later): the "No Names" files belong to KraneOzz, "Clamidia" to Clamidia Hermafrodita, the "PP Bots" files are logo and scene of the player Pepe, and a second file of a kind a team already has is stored as the alternate.
- **Name conflicts from the backup** (left as they are, to review): five teams the backup calls Fragiles, Aguadores, Los Miserables, Los Mosqueteros and Tilin Mazapan have a second roster-identified team in the database with that name (the same team under a different roster).

## Side tournaments and player logos
- `legacy/data/tournaments.json` (git-ignored, from the table you pasted) holds 25 side tournaments; `migration/seed_tournaments.py` loads them with the 26 logo files of the Drive folder (two files belong to Gol de Oro Demolicion Cero). They track no stats and have no dates yet (BR-TOURNAMENT).
- The player logo folder has 12 files: `<Player>` is the logo, `<Player> Bio` the alternate. Pp is Pepe and Vic is Vict0r03. Pepe already had a logo (from the PP Bots team files), so `Pp.jpeg` was stored as his old logo with an estimated end date (a reproducible random day inside his playing range, flagged `dates_estimated`).
