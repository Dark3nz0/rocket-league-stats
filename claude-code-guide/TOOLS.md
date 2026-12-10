# Tools, plugins and skills

Honest split: **used** means it appears in the work; **available** means installed or connected but not needed here.

## Claude Code features used
| Feature | How it helped |
|---|---|
| Built-in tools: Bash, Read, Write, Edit | all code, SQL, docs and git work (Bash was by far the most used) |
| Plan-then-build prompting | the first answer was a set of planning documents, not code |
| Subagents (`Agent` tool) | a research question about Claude Code itself went to the `claude-code-guide` agent; earlier work used agents for read-only checks |
| Web tools (WebFetch, WebSearch) | looking up public pages, for example Drive folder listings and product docs |
| Tool search (deferred tools) | loading rarely used tool schemas only when needed |
| Context compaction / session continuation | long work survived several context resets, with a summary plus the task list in the repo |
| Persistent memory | standing facts (same-player aliases) saved once and reused |
| Permission modes / auto-mode classifier | blocked an unrequested push and a repository-settings change until the user asked; a good safety net |
| Remote Control | explained and enabled so the session can be followed from the desktop or mobile app |
| Git worktrees | one extra worktree was used to run two branches side by side, then removed |

## External tools driven through the terminal
GitHub CLI (`gh`: PRs, checks, merges, rulesets), Git, Docker with Colima, Docker Compose (Postgres 16, backup sidecar,
backend), `psql`, Python virtualenv (psycopg2 for the ETL, behave for conformance, a small OpenAPI export/check script),
Maven/Spring Boot inside the backend image, Flyway migrations, Mermaid for diagrams.

## Plugins in use (installed in this environment)
| Plugin | Role |
|---|---|
| context-mode | keeps big command output out of the conversation: `ctx_execute` runs a script and prints only the answer; hooks may truncate large reads (use filtered output) |
| caveman | response-style plugin that makes replies terse during the session |
| karpathy-skills | coding-guidelines skill pack |

## Skills
No skill was invoked explicitly through the Skill tool in the recorded part of the session. Many skills were *available*
(security audits, Java/Spring reviews, test-driven development, writing plans, git worktrees, PR descriptions, dataviz, and
others) and would be natural fits for the next steps, for example:
- a Java/Spring review skill before the frontend work,
- a PR-description skill to standardize PR bodies,
- a verification skill before merging.

Skills are discoverable with `/` in Claude Code; this project did not need them to reach its milestones.

## MCP servers connected but not used
Artifacts publishing, Docs, Slack, GitHub connector and many others were connected to the account. The work stayed in the
repository and the terminal, which is also why it is easy to reproduce.

## Repository tooling that supports Claude
- `docs/TASKS.md` is the single task list; `docs/BLUEPRINT.md` holds business rules with ids.
- `conformance/` (behave) and `spec/tools/openapi.py` give a pass or fail signal after every change.
- A CI workflow runs two jobs on every PR (`conformance`, with auth off and on, and `bot-tests`); the `require-conformance` ruleset requires both on `main`, and `pull-request-rule` requires pull requests.
- `.github/pull_request_template.md` and the commit conventions keep PRs uniform.
