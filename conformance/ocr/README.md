# Screenshot reader accuracy set (C-5)

A small set of real screenshots with the answer written by a person, so the reader can be scored instead of eyeballed.

## What is needed
1. **About 20 photos** from `legacy/data/screenshots/` (git-ignored). Pick a mix: 2v2, 3v3 and 4v4, a match with AI bots,
   overtime, a 0-0 side (rosca), a tilted or glary photo, a dark one, and at least one where a name is hard to read.
2. **One CSV** (the template already lists 20 photos, spread across the whole set; the two examples are filled in, the other 18 only have the file name: fill their rows, add one row per player, or swap the photo for another) with the true values, one row per player per photo, using [ground-truth.template.csv](ground-truth.template.csv)
   (the two photos in it are examples already checked by eye). Save yours as `legacy/data/ocr_truth.csv` (git-ignored, because
   it holds real names and the photos are private).

## Columns
| Column | Meaning |
|---|---|
| `screenshot` | file name inside `legacy/data/screenshots/` |
| `mode` | `2V2`, `3V3` or `4V4` |
| `blue_score`, `orange_score` | the team numbers (a team with no number shown is 0) |
| `went_overtime` | `yes` or `no` (leave empty if the photo does not show it) |
| `side` | `BLUE` (AZUL) or `ORANGE` (NARANJA) |
| `player_name` | the name **as it should be saved** (the canonical player name, for example `Vict0r03`, not the spelling on screen) |
| `points`, `goals`, `assists`, `saves`, `shots` | the five numbers of the row (PUNTAJE, GOLES, ASISTENCIAS, PARADAS, TIROS) |
| `mvp` | `yes` for the row with the star, else `no` |
| `bot` | `yes` for AI rows (the "AI" icon), else `no` |

The match-level columns repeat on every row of the same photo. Write every row of both teams, bots included.

## How it will be scored
Run it with `scripts/ocr_eval.py` (aliases in the git-ignored `legacy/data/ocr_aliases.csv`, columns `alias,canonical`). Each photo is run through the real reader and compared with its rows: mode, both scores, number of rows, the side and name of
every row (after aliases), every one of the five numbers, MVP and bot flag. Reported as: photos fully correct, cell accuracy,
and a list of every mismatch, plus the token cost of the run. Run again after every prompt or model change to see if it got better.
