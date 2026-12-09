# Future input: the Rocket League Stats API

Status: idea for a distant future version. Nothing is built. Source: <https://www.rocketleague.com/developer/stats-api>
(the page could not be fetched by the assistant, HTTP 403; this note uses only the description the owner pasted:
"The Stats API broadcasts JSON messages over a local socket while a match is in progress. Messages are sent both at a
configurable periodic rate and when specific match events occur. Event data is always emitted on the same tick that
the event occurs, regardless of the user's PacketSendRate"). Field names and event names must be checked against the
official page before any work starts.

## Can the REST API support it? Yes, with a small bridge

The socket is local to the machine that runs the game, so something has to run next to the game, listen to the socket
and talk to our API. The REST API does not need to receive the stream; it only needs the result of each match.

```mermaid
flowchart LR
  G["Rocket League (PC)"] -- "local socket, JSON messages" --> B["Bridge (small program on that PC)"]
  B -- "one request per finished match" --> API["REST API"]
  API --> DB[("PostgreSQL")]
```

1. The bridge keeps the periodic state while a match runs and watches the events.
2. When the match ends it builds one `IngestMatchCommand` (teams, score, players with goals, assists, saves, shots, points, own goals, MVP, overtime) and calls `POST /api/v1/matches`, or `POST /api/v1/matches/drafts` if a person should check it first.
3. The match id the game provides goes into `externalMatchId`, so a retry or a second player's PC never creates a duplicate (the API already refuses a repeated `externalMatchId`).
4. The bridge sends the service token (`Authorization: Bearer ...`, role EDITOR or CAPTURER) and `X-Actor: stats-api:<pc name>`.

## What the API already has for it

| Need | Today |
|---|---|
| One call per finished match with every stat of the end screen | `POST /matches` |
| Dedupe by the game's match id | `externalMatchId` |
| A person checks before saving | capture drafts (`POST /matches/drafts`, `PATCH`, `/confirm`) |
| Machine credential with limited rights | service tokens and the CAPTURER role |
| Who is who | `player_aliases` and `players.external_platform_id` (platform ids can be mapped to our players once) |

## What is missing (all small, none touches the contract's core)

1. An ingestion source row, for example `STATS_API` (one-line migration, like `DISCORD` in V13).
2. Extra stats the game may report that the end screen does not show (the description of the records waiting for replay data: collisions, demolitions, ping, match length, goal speed). They need a new table for per-player and per-match extras and the views that fill the eight NEEDS_DATA records. The matches table stays as it is.
3. Identity mapping from platform ids and in-game names to our players, which the bridge would ask the API for (a lookup by platform id) or keep in a small file.
4. Live use (a scoreboard while the match is still running) is a different feature: it would need pushing data to clients (Server-Sent Events or WebSocket), which the REST API does not do today. Not needed to record results.

## Limits to keep in mind

- It runs where the game runs. Players on consoles are not covered; for those, screenshots and the Discord bot stay the way in. Whether console matches can appear in a PC player's stream (for example as other players in the same lobby) must be read on the official page.
- One match may be seen by several PCs. Deduplication by the game's match id is what makes that safe.
- Until the page is read in full, treat the list of events and fields as unknown.

Related roadmap item: Horizon 4 in [ROADMAP.md](../ROADMAP.md) (task L-8 in [TASKS.md](../TASKS.md)).
