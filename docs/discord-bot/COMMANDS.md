# Discord bot: command reference (C-6)

Plain-language guide with the four ways to record a match (start screenshot, final screenshot, typed, mixed): [../CAPTURE-GUIDE.md](../CAPTURE-GUIDE.md). Screenshots dropped in the channel go to the open draft of the night, which the server tracks (`/matches/drafts/open`); the bot keeps no draft id.

The bot listens in one private channel (`#💻-rl-capture`) and turns chat into the same capture drafts the API already has
(see [API.md](../API.md), "Capture drafts"). Documentation is in English; **the commands themselves are Spanish**.
Prefix: `!`. Status: implemented in `bot/` (v1). Not yet: `!logo` and `!escena` (attach an image to the champion team) and the optional shared attendance endpoint. Reading screenshots needs a reader turned on in the backend (`PYTHON_OCR` or `CLAUDE_VISION`, see [CONTRIBUTING-SETUP.md](../CONTRIBUTING-SETUP.md)); without one the pictures are stored and the data is typed. Bot replies are in Spanish and live in `bot/rlbot/i18n.py` (Spanish default, English with `BOT_LANG=en`).

## How one match is captured

Order does not matter, and everything typed or sent before the end belongs to the same match. The server keeps **one open match** (the latest not yet saved or discarded, for the night's date); the bot keeps no draft id, so a bot restart loses nothing.

1. Teams, typed or from a screenshot: `!azul Hugo Pp Fabri` and `!naranja Krane Mayin` (or `!equipo azul Los Betozz`, `!equipos ...`). `!azul +Hugo -Pp` edits a team without retyping it. The bot asks the API who that roster is (`GET /teams/resolve`) and answers "that is Los Betozz" when the team has a name. A start screenshot also gives names and sides (`!foto inicio`).
2. Optional facts while playing: some stats, `!mz`, `!extra`. The first of these opens the match (`POST /matches/drafts/open`); later ones update it with partial updates (`PATCH`), sending only what changed.
3. The end-of-match screenshot, posted in the channel (`!foto` first, or in the same message, makes sure it counts as the final one). The bot sends it to the open match (`POST /matches/drafts/open/image`), and answers with what was read and any differences. What was typed wins over the final screenshot, which wins over the start screenshot. `!foto quitar` removes a wrong one; `!fotos` lists them.
4. `!ver` to check, fixes with the stat commands, then `!ok`; the bot says where the data came from.

`!nuevo` discards the open match (if any) and opens an empty one; `!cancelar` only discards.
Plain-language version for players: [../CAPTURE-GUIDE.md](../CAPTURE-GUIDE.md).

## Who can use it

An allow-list of Discord user ids in the bot's environment (git-ignored `.env`): `DISCORD_ALLOWED_USERS=<id>,<id>` (Developer Mode in Discord, right-click a user, Copy User ID). Today it holds the owner and Mayin. Users on the list may run every command (the bot uses the EDITOR token). Everybody else in the channel may only run the read commands (`!ver`, `!resumen`, `!previa`, `!finales`, `!historial`, `!duelo`, `!quienes`, `!partidos`, `!borradores`, `!ayuda`); the bot answers "read only" to a write command and sends the read-only token (VIEWER), so the API refuses writes even if the bot has a bug. Every API call carries `X-Actor: discord:<user name>` so the audit log shows who entered what.

## Commands

### Basic flow
| Command | Purpose |
|---|---|
| (photo, no command) | Attaches the image to the open match, or opens one. With a reader configured, fills in what it can read; the server decides start or final from the numbers (use `!foto` to say it). |
| `!nuevo` | Opens an empty match, to type everything by hand. |
| `!ver` | Shows the open match: sides, score, players, MVP, rosca, super rosca, mazapan (when present), what is still missing and the differences between what was typed and the screenshots. |
| `!fotos` | Lists the screenshots of the open match (start or final, read or only stored). |
| `!probar` | Dry run: shows how the match would be saved, saves nothing; the draft stays open. |
| `!ok` | Confirms and saves the match. With `BOT_DRY_RUN=true` the bot behaves like `!probar` and never saves. |
| `!cancelar` | Discards the open match. |
| `!deshacer` | Soft-deletes the last match this user saved tonight. |
| `!borrar <id>` | Soft-deletes a saved match by id (needs the id from `!partidos`). |
| `!partidos` | Lists the last matches of the night with their ids. |

### Teams and score
| Command | Purpose |
|---|---|
| `!azul Hugo Pp Fabri` / `!naranja Krane Mayin` | Players of each side (replaces the list). Mode (2V2/3V3/4V4) comes from the bigger side. The bot looks up whether that roster is a team with a name. |
| `!azul +Hugo -Pp` | Adds (`+`) or removes (`-`) players of a side without retyping the rest; bots stay. Every name needs a sign, or none. Same for `!naranja`. |
| `!foto` / `!foto final` | The next picture counts as the final screenshot. It can also be the text sent together with the picture. A picture with no command is classified by the server (nothing scored = start screenshot, otherwise final). |
| `!foto inicio` | The next picture is the start-of-game screenshot: only names and sides are used. |
| `!foto quitar` | Removes the last picture of the open match (a wrong or duplicated one). |
| `!equipo azul Los Betozz` | Names a side by its team name instead of listing players (the roster is taken from the team). Only for teams that have a name. |
| `!equipos azul Los Betozz vs naranja Krane Mayin` | Both sides in one line: colour, then a team name or players, `vs`, colour, then the other. |
| `!marcador 3-2` | Goals, blue-orange. |
| `!ganador azul` | Shortcut when only the winner is known. |
| `!modo 3v3` | Forces the mode when the sides are uneven. |
| `!extra` | Overtime. |
| `!mz` | Mazapan. Takes no arguments: the team that lost was ahead at some point (inferred from the score, so type `!marcador` first; a draw has no mazapan). Not typing it means the match was not a mazapan. |
| `!nota <text>` | Free-text note on the match. |

### Player stats
| Command | Purpose |
|---|---|
| `!stats Hugo 2 1 3 5 1200` | Shortcut, fixed order: goals, assists, saves, shots, points (1 to 5 values, no negatives). |
| `!goles Hugo 2`, `!asist Hugo 1`, `!salv Hugo 3`, `!tiros Hugo 5`, `!puntos Hugo 1200` | One value at a time, for corrections. |
| `!autogol Hugo 1` | Own goals. |
| `!mvp Hugo` | Match MVP. |
| `!bot azul 1` / `!bot naranja 1` | Fills missing slots with bots (1 to 4). |
| `!quitar Hugo` | Removes a player from the open match. |

### Finals and championship
| Command | Purpose |
|---|---|
| `!final` | Marks the open match as THE final of the night (the crowning match). It has nothing to do with the final screenshot; that is `!foto`. |
| `!campeon "Terapia de choque"` | Name the winning team is crowned under (new champion or a name change). |
| `!logo` / `!escena` | Not in v1 (the bot answers "unknown command"). Planned: attaches an image (sent in the same message) as the champion team's logo or scene. |

### Night roster (arrivals and departures)
| Command | Purpose |
|---|---|
| `!aqui Hugo Mayin` | Who is playing now. |
| `!seva Hugo` | Left; no longer pre-filled in the next match. |
| `!invitado Rafa` | Plays only tonight. |
| `!quienes` | Who is here. |
| `!fecha 2026-12-10` | Date of the night (when entering matches later); `20261210` also works. |
| (no command) | Without `!fecha`, the night is the session day (BR-SESSION-1): Mexico City time minus 6 hours, so a game at 00:30 on Friday is still Thursday's. |

### Match insight and team stats
| Command | Purpose |
|---|---|
| `!previa` | Before or during a match: the two sides of the open match, **bounded to tonight's session** (see below). |
| `!previa Hugo Pp vs Krane Mayin` | Same for any two rosters or team names, still tonight only. |
| `!finales <team>` | All stats of one team (team name, or its players), **finals only**. |
| `!finales <team A> vs <team B>` | Finals played **between those two teams**, finals only. Teams are names or players: `!finales Hugo Pp vs Krane Mayin`. |
| `!historial <team A> vs <team B>` | Full history between the two teams, all time and every match. |
| `!duelo Hugo vs Krane` | Player head to head (opposite sides only). |

Teams in these commands are written as a team name (`Los Betozz`) or as the players that form it (`Hugo Pp Fabri`); the bot resolves them with `GET /teams/resolve`.

What the answers contain (same fields for `!previa`, `!finales A vs B` and `!historial`; they only differ in the bounds sent to `GET /stats/matchup`: `date=<tonight>`, `finalsOnly=true`, none):

| Item | Meaning |
|---|---|
| Record | Meetings, wins of each side, draws, goals for and against, most frequent score, last meeting. |
| Win chance | Wins plus half the draws, smoothed with one imaginary win and loss so a single old 1-0 does not say 100%. With few meetings (tonight's data) it stays close to 50%; the answer says how many meetings it is based on. |
| Rosca | In how many of those meetings either side got a rosca, and the rate. |
| Super rosca | Same for super roscas. |
| Mazapan | How many of those meetings were a mazapan (a side was ahead and lost), and the rate. |
| Colors | Per side: times blue and orange, and the wins on each. |
| Streaks and form | Current run, longest winning run and the last five results of each side, inside the same bounds. |

`!finales <team>` uses `GET /stats/teams/{id}/profile?finalsOnly=true`, which returns the same per-side block (matches, wins, goals, roscas given and suffered, super roscas, mazapans, comeback wins, colors, streaks, form, first and last match) against everybody.

### Queries and help
| Command | Purpose |
|---|---|
| `!resumen` | Summary of the night: matches, roscas, finals, champion, best and worst player. |
| `!borradores` | Open matches (drafts) and their status. |
| `!ayuda` | One command per line with a Spanish description (rows live in `HELP_ES` in `bot/rlbot/i18n.py`; a unit test keeps them in step with the command list). |

## Derived, never typed
Winner and draws, rosca and super rosca (team and player level), records and streaks.

## Backend support

| Need | Endpoint | Status |
|---|---|---|
| Save the match with all stats, mazapan, overtime, final and crowning | `POST /matches`, draft confirm | done |
| Idempotent retries, who entered it, source | `externalRef`, `X-Actor`, `source=DISCORD` | done |
| Type the match first, photo later | `POST /matches/drafts` (no image needed), `PATCH /matches/drafts/{id}` (partial, null removes a field), `POST /matches/drafts/{id}/image` (typed values win over a reader) | done (C-11, V14) |
| Photo only | `POST /matches/screenshot` | done |
| Who is this roster or name | `GET /teams/resolve?players=Hugo,Pp` or `?name=Los Betozz` | done (C-12) |
| Two teams: record, win chance, rosca, super rosca, mazapan, colors, streaks, form; bounds `date`, `from`, `to`, `finalsOnly` | `GET /stats/matchup?team1&team2` | done (C-13) |
| One team against everybody, same bounds | `GET /stats/teams/{id}/profile` | done (C-13) |
| Player head to head | `GET /stats/head-to-head/players` | done |
| Night summary | `GET /sessions/{date}` | done |
| Soft delete and restore | `DELETE /matches/{id}`, restore | done |
| Night roster shared by bot and web app | none; the bot keeps it itself | optional: `/sessions/{date}/attendance` (C-10) |

Legacy source of the insight ideas: `dbo.duelohistorico`, `dbo.duelofecha`, `dbo.duels`, `dbo.comparativabyjugador` in
[`legacy/sql/tournament_stored_procedures.sql`](../../legacy/sql/tournament_stored_procedures.sql).


## Language

Bot replies are Spanish by default. Set `BOT_LANG=en` in `.env` (and pass it to the bot service) for English replies; English command aliases (`!blue`, `!orange`, `!score`, `!show`, ...) then work too. Spanish command names always work. Texts live in `bot/rlbot/i18n.py`; a unit test checks both catalogs have the same keys.
