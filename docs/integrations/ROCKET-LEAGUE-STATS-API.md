# Future input: the Rocket League Stats API

Status: idea for a later version. Nothing is built. Source: the official page "Rocket League Stats API" (saved copy read
on 2026-12-09; check the page again before building, the API may change). Related: Horizon 4 in [ROADMAP.md](../ROADMAP.md),
task L-8 in [TASKS.md](../TASKS.md).

## What the game offers

- The PC client opens a **TCP socket (default port 49123) and/or a WebSocket (49124)** on the player's own machine. Both are local.
- It is switched on by editing `TAStatsAPI.ini` (or `DefaultStatsAPI.ini`) in the game's `TAGame\Config` folder, section `[TAGame.MatchStatsExporter_TA]`: `PacketSendRate` (state packets per second, 0 = off, max 120), `Port`, `WebPort`. The client must be restarted after any change.
- Every message is `{"Event": "...", "Data": {...}}`. Two kinds:
  - `UpdateState`, sent `PacketSendRate` times per second: every player (name, `PrimaryId` = `Platform|Uid|Splitscreen`, team 0 blue / 1 orange, **Score, Goals, Shots, Assists, Saves, Touches, CarTouches, Demos**) and the game (team scores, seconds left, overtime flag, playlist id, arena, winner).
  - Events, sent on the tick they happen whatever the packet rate: `MatchCreated`, `MatchInitialized`, `RoundStarted`, `CountdownBegin`, `GoalScored` (scorer, assister, **goal speed**, goal time, ball location), `StatfeedEvent` (any stat earned, such as a demolition or a save, with main and secondary player), `BallHit`, `BoostPickup`, `CrossbarHit`, `ClockUpdatedSeconds`, `PlayerJoined`, `PlayerLeft`, `MatchPaused/Unpaused`, goal replay events, `MatchEnded` (winner team), `PodiumStart`, `MatchDestroyed`, `ReplayCreated`.
- `MatchGuid` is present only for online or LAN matches.
- The game also **accepts commands** over the same socket (`ChangePOV`, `LoadReplay`, `SeekReplay`, `SetGameSpeed`, `SetHUDVisibility`, `SetMatchPaused`). They steer the spectator camera and replay playback; they do not touch match results.
- Some fields are only sent to spectators (car speed, boost, and so on). The ones above are sent to players too.

## Can the REST API support it? Yes, with a small bridge

The socket is local to the machine that runs the game, so a small program (the bridge) runs next to it, listens to the socket and sends **one request per finished match** to our API. The API does not need the stream.

```mermaid
flowchart LR
  G["Rocket League client (PC)"] -- "TCP 49123 / WebSocket 49124" --> B["Bridge (small program on that PC)"]
  B -- "one POST per finished match" --> API["REST API"]
  API --> DB[("PostgreSQL")]
```

1. The bridge keeps the last `UpdateState` and records every `GoalScored` and `StatfeedEvent` of the match.
2. On `MatchEnded` it builds one match body and calls `POST /api/v1/matches` (or `POST /api/v1/matches/drafts` so a person checks it in Discord first).
3. It sends the service token and `X-Actor: stats-api:<pc name>`.

## How the fields map to what we store

| We store | Stats API | Note |
|---|---|---|
| side BLUE / ORANGE | `TeamNum` 0 / 1 | direct |
| goals, assists, saves, shots | `Goals`, `Assists`, `Saves`, `Shots` | direct |
| points | `Score` | direct |
| team score | `Game.Teams[].Score` | direct |
| overtime | `bOvertime` | direct |
| mode 2V2 / 3V3 / 4V4 | count players per team | do not depend on `PlaylistId` |
| player | `PrimaryId` (platform id) and `Name` | map once to our players (`players.external_platform_id`, aliases) |
| `externalMatchId` (dedupe) | `MatchGuid` | only for online or LAN matches; for others build a key from date, players and score |
| mazapan (`blueLed` / `orangeLed`) | goal sequence from `GoalScored` | **can be computed**, no longer typed by hand |
| MVP | not sent | derive: best `Score` of the winning team |
| own goals | no field | maybe a `StatfeedEvent`; unverified, test with a real match |
| final of the night | not known by the game | stays a person's decision (`!final`) |
| team names | only "Blue" / "Orange" | our team resolution by roster stays |
| bots | not documented | test with a bot match |

## What it unlocks: the records that wait for replay data

| Record (NEEDS_DATA today) | Source in the Stats API |
|---|---|
| Kill them all (demolitions in a match) | `Demos` per player |
| Venado (most demolished in a match) | `StatfeedEvent` Demolish with `SecondaryTarget`, or `Attacker` in `UpdateState` |
| Precoz / Lentiña (fastest and slowest goal) | `GoalSpeed` (Unreal units per second; 1 unit = 1 cm, so mph = value x 0.0224) |
| Que siga la fiesta (longest match) | clock events plus the time between `MatchInitialized` and `MatchEnded` |
| Bumper (collisions in a session) | maybe `CarTouches`; the page says "touches by the car body (not ball)", confirm with a real match |
| The Shadow (unofficial 3x3 goals) | goals per player in private matches, once identified |
| Estás ahí? (ping) | **not offered** |

## What the API still needs (small)

1. An ingestion source row, for example `STATS_API` (one-line migration, as `DISCORD` in V13).
2. Storage for per-player and per-match extras (demolitions, touches, goal speeds, match length): a new table plus views for the records above. The `matches` and `match_player_stats` tables stay as they are.
3. A lookup of a player by platform id for the bridge.
4. Live use (a scoreboard while the match runs) would need server push (Server-Sent Events or WebSocket). Recording results does not.

## Limits and good news

- **Console friends can be in it.** The stream lists every player in the match the PC client is in, so one group member on PC (any platform of the others) is enough to capture the whole lobby. A match with no PC player in it cannot be captured this way, so screenshots and the Discord bot stay.
- It only sees matches while a PC client in that match runs with the setting on. Several PCs in one match produce duplicates; the key (`MatchGuid`) handles that.
- Replays: the bridge could ask the game to `LoadReplay` and `SetGameSpeed` a saved replay, and read the same stream while it plays (`bReplay` is true), which could backfill matches that were never typed in. Untested idea.
- Ping is not offered, so Estás ahí? stays manual.
- Do not build before checking a real match's messages: own goals, bots and `CarTouches` are unverified.
