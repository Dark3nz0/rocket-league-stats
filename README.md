# Rocket League Analytics Platform

## 1\. System Vision & Core Principles

This platform replaces a manual Thursday-night Rocket League tracking workflow with a decoupled, API-first analytics system built with Java 21, Spring Boot 3.3, and PostgreSQL 16\.

## Detailed Architectural Principles

1. **Strict Backend / Frontend Separation:** The backend is a stateless REST API documented via OpenAPI/Swagger. This allows a web dashboard (Phase 2), a screenshot OCR worker (Phase 3), a future mobile app, and automated replay uploaders like BakkesMod (Phase 4\) to share the exact same backend contracts.  
2. **Single Source of Truth (3NF Normalization):** Static summary tables (`historical_players_2026`, `historical_players_alltime`, `historical_teams_*`) and packed JSON text columns (`players`, `myStats`) are retired. All leaderboards, averages, and win/loss streaks are dynamically calculated from normalized `matches` and `match_player_stats` tables.  
3. **Hexagonal Ingestion Port:** All match data—whether typed manually, parsed from a post-game screenshot, or received from an external API—routes through a single `MatchIngestionPort` interface so validation, team/player resolution, and custom metric calculations (`roscas`, `own_goals`) happen in one place.  
4. **Multi-Architecture Portability:** All Docker images (`postgres:16-alpine`, `eclipse-temurin:21-jre-alpine`) support both `linux/amd64` and `linux/arm64`, enabling seamless migration from an Apple Silicon/Intel Mac to a Raspberry Pi or Cloud host.  
5. **Dormant Security Ready-State:** Role-based access control (`ADMIN`, `EDITOR`, `VIEWER`) is wired into Spring Security and toggled via `APP_AUTH_ENABLED=false` during local development, allowing instant activation when exposed publicly.  
* **API-First & Decoupled:** Stateless REST API with OpenAPI/Swagger contracts shared by Web UI, OCR ingestion, and external replay hooks.  
* **3NF Normalization:** Replaces static summary tables and raw JSON blobs with normalized SQL schema and dynamic window-function analytics.  
* **Multi-Arch Support:** Docker stack configured for both linux/amd64 and linux/arm64 (Apple Silicon / Raspberry Pi / Cloud).

## 2. Repository Structure

```
rocket-league-stats/
├── docker-compose.yml       # Postgres + backup sidecar + backend
├── .env.example
├── db/migrations/           # PostgreSQL schema (plain SQL, Flyway format). Immovable, shared by every implementation
├── spec/                    # openapi.json (REST contract, immovable) + tools to export/check it
├── conformance/             # BDD scenarios any implementation must pass (black-box, BASE_URL)
├── backend/                 # reference implementation: Spring Boot 3.3 / Java 21 (replaceable)
├── migration/               # profile_sqlite.py + migrate_sqlite_to_pg.py (legacy SQLite -> Postgres)
├── docs/                    # TASKS.md (plan), REVIEW.md (blueprint review findings)
├── backups/                 # pg_dump output (git-ignored)
├── blueprint.md             # original architecture notes (code now lives in the folders above)
└── rocket_ia.db.sql         # legacy SQLite schema (reference)
```

## 3. Quick start

```sh
cp .env.example .env
docker compose up -d db db-backup backend       # API: http://localhost:8080/swagger-ui.html

# one-time legacy migration (rocket_ia.db is git-ignored; place it in migration/)
cd migration && pip install -r requirements.txt
python profile_sqlite.py rocket_ia.db            # inspect real data first
python migrate_sqlite_to_pg.py --dry-run --me <your player name>
python migrate_sqlite_to_pg.py --me <your player name>
```

Roadmap: [docs/ROADMAP.md](docs/ROADMAP.md). Blueprint (what is fixed, how to rebuild in another stack): [docs/BLUEPRINT.md](docs/BLUEPRINT.md). How it works (architecture, data model, metric definitions): [docs/SYSTEM-OVERVIEW.md](docs/SYSTEM-OVERVIEW.md). What the system tracks and the dashboards it enables: [docs/SHOWCASE.md](docs/SHOWCASE.md). Contributor setup: [docs/CONTRIBUTING-SETUP.md](docs/CONTRIBUTING-SETUP.md). Plan and open decisions: [docs/TASKS.md](docs/TASKS.md). Review of the original blueprint: [docs/REVIEW.md](docs/REVIEW.md).
