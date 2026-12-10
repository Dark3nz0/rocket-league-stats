# Visual overview

Two pictures: how the system is built, and where the project is going. GitHub draws the diagrams below; if your editor
does not, open this file on GitHub. Details live in [SYSTEM-OVERVIEW.md](SYSTEM-OVERVIEW.md), [ROADMAP.md](ROADMAP.md) and
[TASKS.md](TASKS.md).

Legend: green = built and working, amber = in progress or waiting for a decision, grey = planned.

## 1. Architecture (high level)

```mermaid
flowchart LR
  classDef done fill:#d6f5dd,stroke:#2e8b57,color:#12361f
  classDef wip fill:#fff0c2,stroke:#c9981a,color:#4a3600
  classDef plan fill:#eceff3,stroke:#8a94a3,color:#2b3340,stroke-dasharray: 4 3
  classDef store fill:#dbe9ff,stroke:#3b6fb6,color:#10294d

  subgraph People["Thursday night (people and consoles)"]
    P1["Players on consoles<br/>(Discord voice)"]
    P2["Owner / maintainers"]
  end

  subgraph Clients["Clients (any of them can be replaced)"]
    WEB["Web dashboards<br/>leaderboard, profiles, finals"]:::plan
    BOT["Discord bot v1<br/>chat entry in one channel"]:::done
    PHONE["Capture area (web app)<br/>phone-first, roster in one tap"]:::plan
    SW["Swagger UI"]:::done
  end

  subgraph API["Spring Boot REST API (reference implementation)"]
    direction TB
    CTRL["Controllers /api/v1<br/>matches, players, teams, tournaments,<br/>records, stats, drafts, assets"]:::done
    ING["Ingestion port<br/>one set of rules for every source"]:::done
    SEC["Security<br/>tokens and roles (C-8, C-14), JWT login planned"]:::wip
    AUD["Audit log<br/>X-Actor, written by the app"]:::done
    DRAFT["Capture drafts<br/>externalRef dedupe"]:::done
    CHAIN["Reader chain (strategy)<br/>engines tried in order"]:::done
  end

  subgraph Readers["Screenshot readers (swappable)"]
    CV["Claude vision"]:::wip
    OCR["Python OCR service<br/>EasyOCR / Paddle behind REST"]:::plan
    NONE["NONE (manual)"]:::done
  end

  subgraph Data["Data"]
    PG[("PostgreSQL 16<br/>schema V1-V17, views,<br/>no logic in the DB")]:::store
    ASSET[("Asset storage<br/>LOCAL or S3")]:::store
    BK["Nightly backups"]:::done
  end

  subgraph Quality["Contract and checks"]
    SPEC["spec/openapi.json<br/>the contract"]:::done
    CONF["228 BDD scenarios<br/>(behave, throwaway stack)"]:::done
    CI["GitHub Actions<br/>required on main"]:::done
  end

  subgraph Legacy["History (one-time imports)"]
    SQLITE["SQLite app"]:::done
    SQLS["SQL Server backup<br/>20261209"]:::done
    SHEET["Google Sheets<br/>champions, tournaments"]:::done
    ETL["Python ETL<br/>migration/"]:::done
  end

  P1 --> BOT
  P1 --> PHONE
  P2 --> WEB
  P2 --> SW
  WEB --> CTRL
  BOT --> CTRL
  PHONE --> CTRL
  SW --> CTRL
  CTRL --> SEC --> ING
  CTRL --> DRAFT
  DRAFT --> CHAIN
  CHAIN --> CV
  CHAIN --> OCR
  CHAIN --> NONE
  ING --> PG
  DRAFT --> PG
  AUD --> PG
  CTRL --> AUD
  CTRL --> ASSET
  PG --> BK
  SQLITE --> ETL
  SQLS --> ETL
  SHEET --> ETL
  ETL --> PG
  SPEC -. describes .-> CTRL
  CONF -. checks .-> CTRL
  CI -. runs .-> CONF
```

How to read it: every client talks only to the REST API, and only the API writes to PostgreSQL (except the one-time
imports). Because the contract is `spec/openapi.json` and the rules are in the schema, the backend, the dashboards, the
bot and the OCR engine can each be replaced without touching the others (ADR 0001, ADR 0003).

## 2. How a Thursday match gets in (target flow)

```mermaid
sequenceDiagram
  autonumber
  actor Player
  participant Bot as Discord bot / web app capture area
  participant API as REST API
  participant Reader as Reader chain
  participant DB as PostgreSQL
  Player->>Bot: roster ("Hugo arrived") + end-of-match photo
  Bot->>API: POST /matches/screenshot (externalRef, source, X-Actor)
  API->>DB: draft saved (PENDING)
  API->>Reader: read the scoreboard (first engine that answers)
  Reader-->>API: names, scores, stats (or nothing)
  API->>DB: draft OCR_READY
  API-->>Bot: draft with what was read
  Player->>Bot: fix anything wrong, confirm
  Bot->>API: POST /matches/drafts/{id}/confirm
  API->>DB: match, stats, finals and crowning, audit row
  API-->>Bot: saved match (duplicates ignored)
```

## 3. Roadmap

```mermaid
flowchart TB
  classDef done fill:#d6f5dd,stroke:#2e8b57,color:#12361f
  classDef wip fill:#fff0c2,stroke:#c9981a,color:#4a3600
  classDef plan fill:#eceff3,stroke:#8a94a3,color:#2b3340
  classDef far fill:#f6f6f6,stroke:#c4c4c4,color:#6b6b6b,stroke-dasharray: 4 3

  H0["Horizon 0: foundation and real data<br/>schema, API, 228 scenarios, audit,<br/>3 imports, tournaments, records"]:::done
  H1["Horizon 1: usable every Thursday<br/>web dashboards, entry form,<br/>screenshots in the feed, restore drill"]:::plan
  H2["Horizon 2: faster capture<br/>screenshot reader, Discord bot,<br/>web app capture area, roster changes"]:::wip
  H3["Horizon 3: access and hosting<br/>login and roles, move off one Mac,<br/>off-machine backups"]:::far
  H4["Horizon 4: automatic capture<br/>Stats API bridge, replay files, Ballchasing,<br/>replay-only records"]:::far

  H0 --> H1 --> H2 --> H3
  H2 --> H4

  subgraph H2D["Horizon 2 in detail"]
    C12["C-1, C-2 drafts and reader strategy"]:::done
    C8["C-8, C-14 tokens and roles"]:::done
    C6["C-6 Discord bot v1"]:::done
    C7["C-7 capture area"]:::plan
    C10["C-10 roster changes in one tap"]:::plan
    C3["C-3 try a real reader<br/>Claude vision or Python OCR"]:::plan
    C5["C-5 accuracy test set<br/>(best-effort screenshots)"]:::plan
    C12 --> C8 --> C6 --> C7 --> C10
    C12 --> C3 --> C5
  end
  H2 --- H2D
```

| Horizon | Goal | Status |
|---|---|---|
| 0 Foundation | Real history in a clean schema with a stable contract | Done. Open only: some legacy screenshot files [DQ-2] |
| 1 Usable weekly | Stop using the spreadsheet | Next: dashboards, entry form, restore drill |
| 2 Faster capture | A night of matches in minutes | In progress: drafts, reader strategy, tokens and roles, Discord bot v1 and the session script done; the web app capture area and a real-reader trial next |
| 3 Access and hosting | Login, roles, a host other than one Mac | Later |
| 4 Automatic capture | Replays feed the same ingestion rules | Distant; also unlocks the eight replay-only records |

Dates are left out on purpose: order and dependencies matter, not calendar promises (see [ROADMAP.md](ROADMAP.md)).

## 4. What is in the database

```mermaid
flowchart LR
  classDef core fill:#dbe9ff,stroke:#3b6fb6,color:#10294d
  classDef ref fill:#eceff3,stroke:#8a94a3,color:#2b3340
  classDef hist fill:#fff0c2,stroke:#c9981a,color:#4a3600

  players:::core --- match_player_stats:::core
  matches:::core --- match_player_stats
  teams:::core --- matches
  teams --- team_members:::core
  players --- team_members
  matches --- championships:::core
  championships --- championship_roster:::core
  teams --- team_names:::hist
  teams --- team_logos:::hist
  players --- player_logos:::hist
  players --- player_aliases:::hist
  tournaments:::core --- tournament_placements:::core
  record_definitions:::ref --- record_entries:::core
  matches --- pending_match_uploads:::core
  audit_log:::ref
```

Core tables are blue, name/logo/alias history is amber, lookups and logs are grey. The full diagram with every column is
in [ER-DIAGRAM.md](ER-DIAGRAM.md).
