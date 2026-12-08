# How this project was built with Claude Code

A high-level walkthrough of one real project, meant as a sample for people who want to try Claude Code on a non-trivial
job. It is **not** a transcript. It shows the shape of the conversation, the milestones, the habits that worked and the
tools involved.

## The job
A friends' group tracked Rocket League stats in a spreadsheet every Thursday. The goal: turn it into a normalized
PostgreSQL database, a REST backend (Java/Spring) with a contract any other stack can implement, a legacy-data migration,
documentation, and later dashboards. About 2 weeks of calendar time, 17 pull requests, written mostly through conversation.

## Files here
| File | What it holds |
|---|---|
| [TIMELINE.md](TIMELINE.md) | diagrams of the phases and the conversation loop, then a table of milestones with their pull requests |
| [TOOLS.md](TOOLS.md) | what Claude Code features, plugins, skills and external tools were used, and what was available but not used |
| this file | the habits that made it work |

## Habits that worked
1. **Start with a plan, not code.** The first prompt asked for a structured plan, dependencies, a roadmap and "ask me what
   I overlooked". The output was documents (`docs/TASKS.md`, `ROADMAP.md`, `BLUEPRINT.md`) that people review before anything is built.
2. **Keep a running list of open questions in a file.** Questions got ids (Q19, DQ-3...). The user answered in batches
   ("1 yes, 2 yes, 3 ..."), and Claude recorded each answer in the same file. Nothing lived only in the chat.
3. **Fix the immovable parts early.** An ADR says which two things never change (database schema and REST contract), so
   everything else could be swapped later. A conformance suite (behave) proves any implementation honors the contract.
4. **Small PRs through a normal workflow.** Branch, commit with conventions, PR, CI check, merge. Claude did the git and
   `gh` work, but the user decided when to push and when to merge. A repository ruleset and a required CI check keep the
   rules enforced even for Claude.
5. **Verify against real data, not assumptions.** The database was loaded from the real SQLite file, a SQL Server backup and
   spreadsheets. Every doc count was recounted against the database. Several wrong guesses were found this way (a wrong
   rosca definition, an overcounted issue list, corrupt source rows).
6. **Ask when a rule is a business decision.** Claude proposed options with a recommendation; the user chose. Ambiguous
   records, team identity, "is this the same player?" were never guessed silently.
7. **Respect the guardrails.** Claude's permission system stopped a push and a ruleset edit that were not requested; Claude
   reported it and waited. Schema is frozen once merged: changes go in new numbered Flyway files.
8. **Make long sessions survivable.** Sessions were continued after the context filled; a summary carried decisions
   forward, and the task list in the repo was the real memory. A small memory note holds standing facts (for example
   "Vic, Victor and Vict0r03 are the same player").
9. **Review docs as code.** Whole passes checked every markdown file against the current state, and a generated ER
   diagram (`spec/tools/er_diagram.py`) replaced a hand-drawn one that drifted.

## Things to copy
- The prompt shape: context, constraints, "provide a plan", "ask me what is missing".
- One file for questions, one for tasks, one for business rules with stable ids (`BR-...`), tests tagged with those ids.
- Short imperative follow-ups once the plan exists: "merge pr 13", "do A and also C", "go".

## Things to watch
- Large tool output can get cut by plugins that compress it; ask for counts and filtered output instead of dumps.
- Anything outward-facing (pushing, changing repository settings, deleting branches) should be asked for explicitly.
- Treat numbers in docs as claims to re-verify after data changes.
