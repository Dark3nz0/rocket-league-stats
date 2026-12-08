# SRC-4: what happened to the 28 SQL Server stored procedures

Source: [`legacy/sql/tournament_stored_procedures.sql`](../legacy/sql/tournament_stored_procedures.sql) (3,300 lines).
Rule (ADR 0003): nothing is ported as a procedure. Each one became a **view**, an **application endpoint** on top of a
view, or was **dropped** because something we already have does the same.

## Summary
| Group | Old procedures | Now |
|---|---|---|
| Writing a match | `insertplayer`, `insertteam` | dropped: `POST /api/v1/matches` (ingestion rules in code, BR-INGEST) |
| Night recap | `numbers`, `resumeplayers`, `resumeteams`, `campeon`, `best`, `best2`, `worts`, `worts2`, `bestwortsdetal` | **new** views `v_session_*` + `GET /sessions`, `GET /sessions/{date}` (V6, BR-SESSIONS) |
| Head to head | `duelofecha`, `duelohistorico`, `duels` | **new** views `v_team_head_to_head`, `v_player_head_to_head` + `GET /stats/head-to-head/teams|players` (BR-H2H) |
| Current streaks | `streak`, `streakbyplayer`, `streakLoose`, `streakLoosebyplayer` | **new** view `v_player_championship_current` + `GET /stats/players/streaks` (BR-STREAK) |
| Totals | `resumeplayerstotals`, `resumeplayerstotalsbyyear`, `resumeteamstotals`, `resumeteamstotalsbyyear`, `resumeteamstotalsbyteam` | already covered: `v_player_totals`, `v_team_totals`, `GET /stats/players?year=`, `GET /stats/teams` |
| Week over week | `comparativa`, `comparativabyjugador`, `comparativatotal` | already covered: `v_player_period_diff`, `v_team_period_diff`, `GET /stats/*/periods` |
| Chart data | `graficos` | already covered: `GET /stats/players/periods` and the per-night view; the chart itself is a frontend job (F-2) |
| Championship history | `Championsdetail` | covered by championships + roster tables; endpoint `GET /championships` stays task A-7 |

## Procedure by procedure
| Procedure | What it did | Disposition |
|---|---|---|
| `insertplayer` | insert one player row of a match | dropped, ingestion API |
| `insertteam` | insert a team row, find or create the team from up to four players with dynamic SQL | dropped, ingestion API identifies teams by name or roster (BR-TEAMS) |
| `numbers` | matches, distinct teams, roscas of a night | view `v_session_summary` |
| `resumeplayers` | wins, losses, goals, mvps, roscas, assists, saves, own goals per player for a night | view `v_session_player_summary` |
| `resumeteams` | the same per team | view `v_session_team_summary` |
| `campeon` | champion team of a night with its total titles | `championships` joined in `GET /sessions/{date}` |
| `best`, `best2` | best player of a night (most wins, MVP tie-break) plus the two teammates | application logic over `v_session_player_summary` and `v_player_shared_wins` (BR-SESSIONS-2) |
| `worts`, `worts2` | worst player of a night (most losses) plus teammates | same, mirrored |
| `bestwortsdetal` | cursor over the nights building a best/worst table | the same recap, one night at a time |
| `duelofecha`, `duelohistorico` | two teams: matches, wins, goals, roscas, most frequent score; for a night or ever | `GET /stats/head-to-head/teams?team1&team2[&date]` |
| `duels` | the same for rosters of up to four players, resolving the team with dynamic SQL | teams are resolved by id (`GET /teams`, members); players facing each other: `GET /stats/head-to-head/players` |
| `streak`, `streakbyplayer` | cursor counting back the consecutive championship weeks a player's team won | `current_win_streak` in `v_player_championship_current` |
| `streakLoose`, `streakLoosebyplayer` | the same for lost weeks | `current_loss_streak` in the same view |
| `resumeplayerstotals` | all-time totals per player (cursor and temp table) | `v_player_totals` (`GET /stats/players`) |
| `resumeplayerstotalsbyyear` | the same for one year | `GET /stats/players?year=` |
| `resumeteamstotals`, `resumeteamstotalsbyyear` | totals per team, ever or per year | `v_team_totals`, `GET /stats/teams` |
| `resumeteamstotalsbyteam` | totals of one roster | `GET /stats/teams` (team identity is the roster, BR-TEAMS) |
| `comparativa`, `comparativabyjugador`, `comparativatotal` | this week against last week, per player or all | `v_player_period_diff`, `v_team_period_diff` (`/stats/players/periods?type=WEEK`) |
| `graficos` | win rate per date for every player, for charts | periods endpoints; cumulative curves are drawn by the frontend |
| `Championsdetail` | list of championships with the four players | `championships` + `championship_roster`; `GET /championships` is A-7 |

## Where the new pieces are
- Migration: `db/migrations/V6__session_and_head_to_head_views.sql` (plain SELECTs, no functions).
- Code: `SessionController`, `HeadToHeadController`.
- Contract: `spec/openapi.json`; rules `BR-SESSIONS-1/2`, `BR-H2H-1`, `BR-STREAK-1`; scenarios in `conformance/features/sessions.feature`.

## Notes
- Several old procedures were built from cursors and temp tables; set-based views give the same numbers without loops.
- Differences on purpose: bots never count as best or worst, and the streak uses the championship weeks the player took part in.
- Not ported because nothing needed them: the per-name result tables of `bestwortsdetal` and the dynamic SQL of `duels`.
