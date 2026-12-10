# <Project name>: instructions for Claude

## What this is
<Two sentences: the product, who uses it, what "done" looks like.>

## Build, test, run
- Build: `<command>`
- Tests (the same check CI runs): `<command>`
- Start locally: `<command>`; health check: `<command>`

## Where things are
- Tasks: `docs/TASKS.md`. Open questions: `docs/QUESTIONS.md`. Decisions: `docs/adr/`.
- Business rules with ids: `<file>`. Tests carry those ids.

## Conventions
- Commits and PR titles: `type: Subject` (feat, fix, refactor, chore, perf, ci, ops, build, docs, style, revert, test), 50 characters, no trailing period.
- One task = one PR. Update the task file and docs in the same PR.
- <Language for code, docs, UI text, replies to users.>

## Never
- Never push to the default branch, never merge unless told, never change repository settings or rulesets unasked.
- Never print, log or commit secrets. Secrets live only in the git-ignored `.env`.
- Never edit an applied migration; add a new numbered file.
- <Project-specific immovable parts.>

## Ask first
- Business decisions (list the recurring ones).
- Anything outward-facing: pushing, opening PRs not requested, deleting data, restarting shared services.

## Standing facts
- <Aliases, who decides what, anything Claude should not have to be told twice.>
