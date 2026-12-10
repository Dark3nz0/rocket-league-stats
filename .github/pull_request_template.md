## What and why

PR title: `type: Subject` (feat, fix, refactor, chore, perf, ci, ops, build, docs, style, revert, test)

## Blueprint checklist
- [ ] Behaviour change? A scenario in `conformance/features` was added or updated (and failed before the fix)
- [ ] API change? `python spec/tools/openapi.py export` was run and `spec/openapi.json` is committed
- [ ] Schema change? New file in `db/migrations` (applied migrations are never edited; `V1` is frozen, add the next number)
- [ ] New or changed rule? `docs/BLUEPRINT.md` updated
- [ ] Nothing in the frontend depends on backend code, only on `spec/openapi.json`

## Testing
