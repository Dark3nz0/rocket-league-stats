# How this project was built with Claude Code

A high-level walkthrough of one real project, meant as a sample for people who want to try Claude Code on a non-trivial
job. It is **not** a transcript. It shows the shape of the conversation, the milestones and the tools involved. To reuse
the approach on another project, start with the [playbook](PLAYBOOK.md) and the [templates](templates/).

## The job
A friends' group tracked Rocket League stats in a spreadsheet every Thursday. The goal: turn it into a normalized
PostgreSQL database, a REST backend (Java/Spring) with a contract any other stack can implement, a legacy-data migration,
documentation, a Discord bot to capture matches, and later dashboards. About 2 weeks of calendar time, dozens of pull
requests, written mostly through conversation.

## Files here
| File | Audience | What it holds |
|---|---|---|
| [PLAYBOOK.md](PLAYBOOK.md) | a team adopting the approach | the reusable method: setup checklist, who may do what, the loop for one change, habits, pitfalls, skills to add later |
| [templates/](templates/) | a team adopting the approach | starter `CLAUDE.md`, task list, questions file, ADR, PR template, runbook script skeleton |
| [TIMELINE.md](TIMELINE.md) | readers of this project's story | diagrams of the phases and the conversation loop, then a table of milestones with their pull requests |
| [TOOLS.md](TOOLS.md) | readers of this project's story | what Claude Code features, plugins, skills and external tools were used, and what was available but not used |
| this file | everyone | the index and the job |

## What this project shows
- Files as memory: `docs/TASKS.md`, `docs/BLUEPRINT.md`, ADRs and a questions list carried decisions across sessions.
- Frozen contracts and a conformance suite, so the implementation could change without breaking anything.
- A normal pull-request workflow with a required CI check, enforced by a repository ruleset even for Claude.
- Real data as the test: every number in the docs was recounted against the database.
- A runbook script (`scripts/session.sh`) so the weekly routine does not need a Claude session.

The habits behind these points are written as rules in the [playbook](PLAYBOOK.md), sections 3 to 7.
