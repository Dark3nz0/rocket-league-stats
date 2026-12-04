# ADR 0002: The blueprint is executable (BDD conformance suite)

Status: accepted

## Context
A written description is not enough to prove a rebuilt system behaves the same. We need a check that any implementation can be run against.

## Decision
- Behaviour is described as Gherkin scenarios in `conformance/features`, expressed only through HTTP calls and JSON assertions.
- The runner is black-box (`BASE_URL`), implemented once in Python (`behave`) with a deliberately small step vocabulary, so it can be ported to any other Gherkin runner.
- Scenarios use run-unique names (`{{run}}`) and distinct date windows, so they work on a non-empty database and can run in parallel with other data.
- CI runs the suite and an OpenAPI drift check on every PR and on `main`.
- The rules the DB and the contract cannot express are listed in `docs/BLUEPRINT.md` with ids (BR-*) matching the feature tags.

## Alternatives considered
- Cucumber-JVM next to the Java code: couples the tests to the stack we want to leave.
- Contract tests only (Schemathesis / Dredd): catch shape drift but not business rules.
- Moving business rules into the database (a function per use case): attractive, decide before a second implementation (see BLUEPRINT section 6).

## Consequences
- New behaviour starts as a failing scenario. Bugs get a scenario before the fix.
- The first run of the suite already found three bugs in the reference implementation (draw winner, stale label after crowning, 500 on date filters).
