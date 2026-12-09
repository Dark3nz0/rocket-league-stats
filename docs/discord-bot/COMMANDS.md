# Discord bot: command reference (proposal, C-6)

The bot listens in one private channel (`#rl-captura`) and turns chat into the same capture drafts the API already has
(see [API.md](../API.md), "Capture drafts"). Documentation is in English; **the commands themselves are Spanish**.
Prefix: `!`. Status: proposal for review, nothing is implemented yet.

## How one match is captured

Order does not matter, and everything typed before the photo belongs to the same match:

1. `!azul Hugo Pp Fabri` and `!naranja Krane Mayin` (or `!equipo azul Los Betozz`). If the players of a side already form a team with a name, the bot says so ("that is Los Betozz").
2. Optional facts while playing: `!mz azul`, `!extra`.
3. The end-of-match photo, posted in the channel. The bot attaches it to the open match.
4. `!ver` to check, fixes with the stat commands, then `!ok`.

The bot keeps **one open match per channel**. A new photo or `!nuevo` while one is open asks whether to discard it first.

## Who can use it

An allow-list of Discord user ids in the bot's environment: `DISCORD_ALLOWED_USERS=123,456` (Developer Mode in Discord, right-click a user, Copy User ID). Messages from anyone else are ignored without an answer. Optionally a Discord role id (`DISCORD_ALLOWED_ROLE`) can be used instead of listing users. Every API call carries `X-Actor: discord:<user name>` so the audit log shows who entered what.

## Commands

### Basic flow
| Command | Purpose |
|---|---|
| (photo, no command) | Attaches the image to the open match, or opens one. With a reader configured, fills in what it can read. |
| `!nuevo` | Opens an empty match, to type everything by hand. |
| `!ver` | Shows the open match: sides, score, players, flags and what is still missing. |
| `!ok` | Confirms and saves the match. |
| `!cancelar` | Discards the open match. |
| `!deshacer` | Soft-deletes the last match this user saved tonight. |
| `!borrar <id>` | Soft-deletes a saved match by id (needs the id from `!partidos`). |
| `!partidos` | Lists the last matches of the night with their ids. |

### Teams and score
| Command | Purpose |
|---|---|
| `!azul Hugo Pp Fabri` / `!naranja Krane Mayin` | Players of each side. Mode (2V2/3V3/4V4) comes from the bigger side. The bot looks up whether that roster is a team with a name. |
| `!equipo azul Los Betozz` | Names a side by its team name instead of listing players (the roster is taken from the team). Only for teams that have a name. |
| `!marcador 3-2` | Goals, blue-orange. |
| `!ganador azul` | Shortcut when only the winner is known. |
| `!modo 3v3` | Forces the mode when the sides are uneven. |
| `!extra` | Overtime. |
| `!mz azul` / `!mz Los Betozz` | Mazapan: that team (side or team name) was ahead at some point and lost. |
| `!mz ninguno` | Nobody was ahead (explicit "no"). Without it the flag stays unknown. |
| `!nota <text>` | Free-text note on the match. |

### Player stats
| Command | Purpose |
|---|---|
| `!stats Hugo 2 1 3 5 1200` | Shortcut, fixed order: goals, assists, saves, shots, points. |
| `!goles Hugo 2`, `!asist Hugo 1`, `!salv Hugo 3`, `!tiros Hugo 5`, `!puntos Hugo 1200` | One value at a time, for corrections. |
| `!autogol Hugo 1` | Own goals. |
| `!mvp Hugo` | Match MVP. |
| `!bot azul 1` / `!bot naranja 1` | Fills a missing slot with a bot. |
| `!quitar Hugo` | Removes a player from the open match. |

### Finals and championship
| Command | Purpose |
|---|---|
| `!final` | Marks the open match as the final of the night. |
| `!campeon "Terapia de choque"` | Name the winning team is crowned under (new champion or a name change). |
| `!logo` / `!escena` | Attaches an image (sent in the same message) as the champion team's logo or scene. |

### Night roster (arrivals and departures)
| Command | Purpose |
|---|---|
| `!aqui Hugo Mayin` | Who is playing now. |
| `!seva Hugo` | Left; no longer pre-filled in the next match. |
| `!invitado Rafa` | Plays only tonight. |
| `!quienes` | Who is here. |
| `!fecha 2026-12-10` | Date of the night (when entering matches later). |

### Match insight (the "stored procedure" commands)
| Command | Purpose |
|---|---|
| `!previa` | Before or during a match: facts about the two sides of the open match (see below). |
| `!previa Hugo Pp vs Krane Mayin` | Same for any two rosters or team names, without opening a match. |
| `!duelo Hugo vs Krane` | Player head to head (opposite sides only). |

`!previa` answers, for side A vs side B:

| Item | Meaning |
|---|---|
| Record | Matches, wins of each side, draws, goals for and against, the most frequent score, last meeting. |
| Win chance | From their history (wins plus draws counted half, smoothed so a 1-0 history does not say 100%); falls back to each side's general win rate when they have few meetings. |
| Rosca chance | Share of past meetings (and of each side's matches) that ended in a rosca for either side. |
| Super rosca chance | Same, for super roscas. |
| Mazapan | How many times each side lost after being ahead, and how often a match between them ends that way. |
| Colors | How many times each side has played blue and orange, and its win rate on each. |
| Streaks | Current run for each side and the longest run against each other. |
| Form | Each side's last five results. |

### Queries and help
| Command | Purpose |
|---|---|
| `!resumen` | Summary of the night: matches, scores, champion. |
| `!borradores` | Open matches (drafts) and their status. |
| `!ayuda` | Lists the commands. |

## Derived, never typed
Winner and draws, rosca and super rosca (team and player level), records and streaks.

## Backend support today

| Need | Today | Gap |
|---|---|---|
| Save the match with all stats, mazapan, overtime, final and crowning | Supported (`POST /matches`, draft confirm) | none |
| Idempotent retries, who entered it, source | Supported (`externalRef`, `X-Actor`, `source=DISCORD`) | none |
| Photo to draft, read by the configured reader | Supported (`POST /matches/screenshot`) | none |
| Typing the match before the photo | **Not supported**: a draft can only be created with an image, and `PUT /matches/drafts/{id}` needs a full valid match body | C-11: create an empty draft, attach the image later, accept partial updates. Workaround: the bot keeps the open match in memory and creates the draft when the photo arrives (loses the match if the bot restarts) |
| "Does this roster have a team name?" | Teams and their names are listed (`GET /teams`) but there is no lookup by roster | C-12: `GET /teams/resolve?players=...` |
| Record between two teams | Supported (`GET /stats/head-to-head/teams`: matches, wins, draws, goals, roscas, most frequent score) | needs team ids, so C-12 first |
| Player head to head | Supported (`GET /stats/head-to-head/players`) | none |
| Win chance, rosca and super rosca chance, mazapan counts, blue/orange counts, streaks, form | Not supported; head to head has none of them | C-13: `GET /stats/matchup?blue=...&orange=...` returning all items of the table above |
| Night roster shared by bot and phone page | Not supported; the bot would keep it itself | optional: `/sessions/{date}/attendance` (C-10) |
| Night summary | Supported (`GET /sessions/{date}`) | none |
| Soft delete and restore | Supported (`DELETE /matches/{id}`, restore) | none |

Legacy source of the insight ideas: `dbo.duelohistorico`, `dbo.duelofecha`, `dbo.duels`, `dbo.comparativabyjugador` in
[`legacy/sql/tournament_stored_procedures.sql`](../../legacy/sql/tournament_stored_procedures.sql).
