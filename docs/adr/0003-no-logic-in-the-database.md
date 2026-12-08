# ADR 0003: No stored procedures or functions; the database holds data and views only

Status: accepted (decided by the product owner while porting the SQL Server procedures, SRC-4)

## Context
The legacy SQL Server system kept its logic in 28 stored procedures (cursors, temp tables, dynamic SQL). That is hard to
version, hard to test and ties the data to one engine. The data is small (about 1,300 matches), so there is no performance
reason to push work into the database. We also want to be able to leave PostgreSQL, and to scale by adding application
instances, not by tuning database code. This closes BP-5 / Q16.

## Decision
- **No stored procedures and no functions in the database.** Business rules live in application code, tested by the
  conformance suite (ADR 0002).
- **Metrics are plain views** (BR-STATS and the `v_*` views): `SELECT` with `CASE`, `GROUP BY`, joins, window functions.
  Prefer ANSI constructs; avoid engine-specific functions in new views.
- Everything that is not a plain view or a table (parameters, ranking choices, tie-breaks, highlights) is done in the
  application on top of views.
- Schema changes are numbered Flyway files (`V<n>__...sql`), plain SQL, reviewed like code. No schema edits after merge.
- PostgreSQL-only features are allowed only where the data would otherwise be unsafe, and each one is listed below so a
  migration to another engine knows what to replace.

## Existing exceptions (task DB-1; functions, one-side trigger and audit triggers removed in V7/V8)
| What | Where | Plan |
|---|---|---|
| `team_name_on(team, date)`, `team_label(team, date)` SQL functions used by `v_match_results` | V1, **removed V7** | express as a join over `team_names` in the view, no function |
| `audit_row()` trigger function and the `trg_audit_*` triggers | V1, V3, V4, **removed V8** | audit log now written by the application (`audit` package: JPA event listener + `AuditLog.track` at JDBC write sites); same table, same JSON rows, actor from header `X-Actor`. Python ETL loads are not audited |
| `check_human_one_side()` trigger | V4, **removed V7** | already validated in ingestion; keep the rule in code only |
| `EXCLUDE USING gist` (non-overlapping dates for names and logos) and `CREATE EXTENSION btree_gist` | V1 | check overlaps in the service (the PUT endpoints already surface 409); keep the constraint only while the engine is PostgreSQL |
| `date_trunc`, `FILTER (WHERE ...)`, `string_agg` in older views | V1 | rewrite with `CASE` and ANSI date arithmetic when touched |

Until DB-1 is done these keep working; no new function, procedure or trigger may be added.

## Alternatives considered
- Keep logic in SQL functions (`fn_ingest_match`): fewer lines in the application, but one engine, harder versioning and testing.
- ORM-only (no views): metrics would be recomputed in code at every call and each rewrite would reimplement them; views are
  the portable description of a metric.

## Consequences
- Rewriting the backend in another stack means reimplementing the API and ingestion rules, not database code.
- Views stay readable SQL that any engine can run with small changes.
- New work is checked in review against this list.
