# How to record a match (for players)

You do not need to know anything technical. Everything happens in the Discord channel of the bot: you type short commands that start with `!` and you drop screenshots into the chat. The bot keeps **one open match at a time**; every message and every picture goes into that match, so you never have to say which one.

Only people on the bot's list can write commands or send pictures. Anyone can ask questions (`!ayuda` shows everything).

## The idea in one minute

A match can be recorded with **typed commands**, with **screenshots**, or with **both mixed in any order**:

- **Start screenshot**: the scoreboard picture taken when the game starts. All the numbers are zero, but it shows who plays on each team. The bot uses it only for names and sides.
- **Final screenshot**: the scoreboard at the end of the game, with the real numbers.
- **Typed commands**: anything you write. They fix and complete what the screenshots said.

If two sources disagree, the bot keeps the most trustworthy one:

1. what a person typed
2. the final screenshot
3. the start screenshot

`!ver` shows the match as it is right now, and lists any disagreement it found ("check these differences"). Nothing is saved until someone types `!ok`; when it saves, the bot also says where the data came from (what you typed, the final screenshot, the start screenshot) and how many differences it found.

## The four ways to record a match

### A. Start screenshot, final screenshot, fixes by command

1. When the game starts, drop the start screenshot in the channel. The bot answers that it read the start screenshot and has the teams.
2. When the game ends, drop the final screenshot. The bot answers that it read the final screenshot and merged it.
3. Type `!ver` and read it. If something is wrong, fix it with a command (see "Fixing things" below). If the team that lost was ahead at some point (a mazapan), type `!mz` (no extra words; the score must be set first).
4. Type `!ok` to save. Want to rehearse first? Type `!probar`: the bot shows how the match would be saved, but saves nothing and the match stays open.

### B. Teams typed at the start, final screenshot at the end

1. When the game starts, type the teams: `!azul Hugo Pp` and `!naranja Krane Mayin` (add `!modo 2v2` if needed).
2. At the end, drop the final screenshot. The numbers are added to the players you typed.
3. `!ver`, fix if needed, `!ok`.

### C. Everything typed

1. `!nuevo`, then `!azul Hugo Pp` and `!naranja Krane Mayin`.
2. `!marcador 3-2` for the score. For each player: `!stats Hugo 2 1 3 5 1200` (goals, assists, saves, shots, points) or one number at a time with `!goles Hugo 2`, `!asist`, `!salv`, `!tiros`, `!puntos`. `!mvp Hugo` marks the MVP.
3. `!ok` to save.

### D. Start screenshot, everything else typed

1. Drop the start screenshot when the game starts. The teams are filled in.
2. At the end, type the score and the stats as in C.
3. `!ok`.

You can also start with one way and change your mind: typing and screenshots always mix.

## How to attach a screenshot

- **Discord on the computer**: drag the picture into the message box and press Enter, or use the `+` button, then Upload a file. You can also paste it with Ctrl+V (Cmd+V on Mac).
- **Discord on the phone**: tap the `+` (or the picture icon) next to the message box, choose the screenshot, and send. You do not need to write any text with it.
- Use a real screenshot or a clear photo of the screen. Maximum size is 10 MB. Straight pictures work best; very tilted photos or glare can be misread, so look at the result with `!ver`.
- Send the picture in the **same channel** as the commands.
- If you send the same picture twice, the bot says it was already there and does nothing.

### What the bot answers to a picture

| Bot says | What it means |
|---|---|
| Start screenshot read | It was the start picture (all zeros). Names and sides are in. |
| Final screenshot read and merged | It had real numbers. They are in the match, and the bot shows the match as it understood it right after. |
| Photo stored; no reader is configured | The picture is saved but nobody can read it automatically. Type the data. |
| That photo was already in the open match | Duplicate, ignored. |
| Check these differences | Something typed or read does not agree. The list says what; what you typed already won. Fix it or ignore it if the typed value is right. |

The reading is automatic, so **always check with `!ver` before `!ok`**.

## Fixing things

| I want to... | Type |
|---|---|
| change who plays on a team | `!azul Hugo Pp` (replaces that team's list) |
| add or remove one player without retyping | `!azul +Fabri` or `!azul -Pp` (also `!naranja`; all names with a sign) |
| tell the bot what the next picture is | `!foto` (final screenshot) or `!foto inicio` (start screenshot); you can write it in the same message as the picture |
| remove a wrong picture | `!foto quitar` (the last one); `!fotos` lists them |
| name a team | `!equipo azul Los Betozz` |
| fix a number | `!goles Hugo 2`, `!asist`, `!salv`, `!tiros`, `!puntos`, `!autogol Hugo 1` |
| set the score | `!marcador 3-2` |
| say which team won | `!ganador azul` |
| the game went to overtime | `!extra` |
| the losing team was ahead at some point (mazapan) | `!mz` (set the score first; no mazapan if you never type it) |
| mark a bot player | `!bot azul 1` |
| remove a player | `!quitar Hugo` |
| mark it as THE final of the night (the crowning match; not the same as the final screenshot) | `!final` (and `!campeon "Name"` for the winners' team name) |
| throw the open match away and start again | `!cancelar` or `!nuevo` |
| undo the last saved match | `!deshacer` (or `!borrar <number>`) |
| see the match so far | `!ver` |
| see everything the bot can do | `!ayuda` |

A player who left and was replaced by a bot is normal: the final screenshot may show a bot where the start screenshot showed a person. The bot lists it as a difference; if the final table is right, ignore it. If a player scored goals and then disconnected, the team score can be higher than the sum of the goals shown: that is valid, just type `!marcador` to be sure the score is right.

## Good to know

- **Names**: typing `Pp` or `Vic` works, the bot knows nicknames and typos from earlier nights.
- **Date**: the night counts from afternoon until 6 a.m. Mexico City time. Use `!fecha 2026-12-10` only if it picked the wrong day.
- **A match left open from another day**: if the bot says there is an open match of another day, use `!fecha <that day>` to continue it or `!cancelar` to throw it away. `!fecha` also moves the open match to the new night.
- **One match at a time**: there is no way to play two games at once in the bot. Finish with `!ok` or `!cancelar` before starting the next.
- **Nothing is lost if the bot restarts**: the open match is stored in the system, not in the bot.
- **Nothing is saved until `!ok`**.

## For whoever runs the system

- The automatic reading of pictures needs a reader turned on (the local Python reader or Claude vision); see `ocr-py/README.md` and `docs/CONTRIBUTING-SETUP.md`. Without one the bot still stores the pictures and everything is typed.
- Programs (the web or phone app, scripts) use the same ideas through the API: `POST /api/v1/matches/drafts/open/image` (kind AUTO, ROSTER or SCOREBOARD), `GET` and `POST /api/v1/matches/drafts/open`, `PATCH /api/v1/matches/drafts/{id}`; see `docs/API.md` and rules BR-DRAFT-5 to BR-DRAFT-7 in `docs/BLUEPRINT.md`.
- Start screenshots are rare in practice, so scenarios A and D are supported but have low priority; B and C are the usual ways. Not yet verified: how well the start screenshot (all zeros) is read by the automatic reader; only final scoreboards were measured so far. If a start picture is misread, type the teams.
