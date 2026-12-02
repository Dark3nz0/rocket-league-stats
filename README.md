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

## 2\. Repository Structure Summary

```
rocket-league-tracker/
├── docker-compose.yml               # Multi-arch stack (Postgres + Spring Boot + Backup sidecar)
├── .env.example                     # Environment template
├── README.md                        # Quick-start guide
├── backups/                         # Daily pg_dump volume mount
├── backend/                         # Java 21 + Spring Boot REST API
├── migration/                       # Legacy SQLite ETL scripts
└── frontend/                        # React + TypeScript + Tailwind SPA
```

## 3\. Contributor Quick-Start Guide

1. **Clone & Setup Environment:** Copy `.env.example` to `.env`.  
2. **Start Services:** Run `docker compose up -d db db-backup backend`.  
3. **Run Migration:** Place `rocket_ia.db` in `migration/` and run `python migrate_sqlite_to_pg.py`.  
4. **Access API Docs:** Open `http://localhost:8080/swagger-ui.html` in your browser.