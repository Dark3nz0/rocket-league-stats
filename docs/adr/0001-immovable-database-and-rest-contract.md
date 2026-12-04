# ADR 0001: The database schema and the REST contract are immovable

Status: accepted

## Context
The team will build with Java/Spring and React/TypeScript now, but wants to be free to replace any layer
(Python, Go, .NET, Angular...) without rewriting the product, and to let contributors from other stacks help.

## Decision
- PostgreSQL is the only data store. Its schema (`db/migrations`) is the single source of truth for data and for metric definitions (views).
- The REST API under `/api/v1`, described by `spec/openapi.json`, is the only way clients talk to the system.
- Everything else (language, framework, ORM, frontend, storage backend for images) is an implementation detail and must stay replaceable.

## Consequences
- Migrations live outside the backend folder, written in plain SQL.
- Metrics are SQL views, not code, so every implementation reports the same numbers.
- Frontends generate clients from `spec/openapi.json`, never from backend code.
- Breaking the contract or the schema needs an explicit, versioned change (`/api/v2`, new migration), never an accidental one: CI checks drift.
