# Playbook: working on a project with Claude Code

For a team that wants to repeat what worked in this repository, on a different project. It is written for people. Nothing
here depends on Rocket League, Java or PostgreSQL; places that use this project as an example say "(example)". The story of the original project is in [README.md](README.md), the
milestones in [TIMELINE.md](TIMELINE.md), the tools in [TOOLS.md](TOOLS.md), and starter files in [templates/](templates/).

How to adopt it, in this order:
1. Read this playbook once and agree on section 3 (what Claude may do alone) as a team.
2. Copy the files in `templates/` into your repository and fill the blanks (section 2).
3. Run a first small task end to end (section 4). Only then add automation (section 8).

## 1. The idea in one paragraph
The chat is disposable; the repository is the memory. Everything that matters (plan, open questions, decisions, rules,
task status) lives in a few markdown files that people review like code. Claude reads and updates those files, works in
small pull requests, and a required CI check plus a repository ruleset enforce the rules even when nobody is watching.
Humans decide business questions and when anything outward-facing happens (push, merge, settings, secrets).

## 2. Day 0 setup checklist
- [ ] Repository with a default branch that only accepts pull requests (a **ruleset** or branch protection).
- [ ] A fast CI job that proves the system still works (tests, conformance suite, build). Mark it **required**. A check
      only appears in the required-checks list after it has run once, so open a throwaway PR first.
- [ ] `CLAUDE.md` at the root (template: [templates/CLAUDE.md](templates/CLAUDE.md)): how to build and test, conventions,
      what never to touch, what needs permission, the language rules.
- [ ] One file for tasks, one for open questions, one for decisions/ADRs (templates provided).
- [ ] PR template and commit-message convention ([templates/pull_request_template.md](templates/pull_request_template.md)).
- [ ] Secrets only in a git-ignored `.env`, with a committed `.env.example` that lists every variable with an empty value.
- [ ] A one-command way to start and check the system locally (example: `scripts/session.sh start|stop|restart|doctor`).
- [ ] Memory: tell Claude the standing facts once (aliases, who decides what, preferred language) so they survive sessions.

## 2b. Your first week, step by step
Each step ends with something you can check. Do not skip ahead; the later steps lean on the earlier ones.
| Day | Do | Done when |
|---|---|---|
| 1 | Run the section 2 checklist. Write `CLAUDE.md` with the build and test commands and the "never" list. Open a throwaway PR so the CI check appears, then mark it required. | A PR cannot merge without green CI, and Claude can run the tests from a fresh clone |
| 2 | First prompt: context, constraints, "provide a plan and ask me what I overlooked". Do not ask for code. Review the plan documents as a team. | `TASKS.md` and `QUESTIONS.md` exist and every question has an owner |
| 3 | Answer the questions in one batch. Write the one or two decisions that must never change as ADRs. | Questions show a decision and a date; ADRs are merged |
| 4 | Pick the smallest task. Run the loop in section 4 end to end, including the human merge. | One merged PR with a test, updated docs and a ticked task |
| 5 | Retrospective: what did Claude ask that it should not have, what did it do that needed asking? Update the table in section 3 and `CLAUDE.md`. | The next task needs fewer corrections |
| 6 onward | Repeat the loop. Add the runbook script once you start the system by hand twice. Think about skills (section 8) only when a step has repeated three times. | |

## 3. Who may do what
| Claude may do on its own | Claude asks first (or is told explicitly) |
|---|---|
| Read the repository, run tests, build, run local containers | `git push`, opening a PR when not asked, **merging**, deleting branches |
| Edit files on a branch, commit locally | Changing repository settings, rulesets, CI secrets, permissions |
| Query read-only data, recount numbers | Deleting or overwriting data, running migrations on real data |
| Propose options with a recommendation | Business decisions (what counts as a win, who is the same player) |
| Update the task, question and decision files | Anything that sends content to an outside service |
Write this table into `CLAUDE.md`. The permission system of Claude Code is the safety net, not the policy.

## 4. The loop for one change
1. **Task** exists in the task file with an id (or is added first). One task, one PR, ideally under a day.
2. **Plan** in two or three lines; for anything with a business rule, Claude lists the options and recommends one.
3. **Test first** where behaviour changes: a scenario or unit test that fails before the fix.
4. **Build** on a branch; run the real check locally (the same one CI runs).
5. **PR** with the template filled; CI runs.
6. **Human merges** (or says "merge"). Claude waits for the required checks, then merges, then updates `main` locally.
7. **Docs and task file** updated in the same PR, not later.

## 5. Habits that worked
1. **Plan before code.** The first prompt asks for a structured plan, dependencies, a roadmap, and "ask me what I
   overlooked". The output is documents people review before anything is built.
2. **Questions live in a file, with ids.** Answers come in batches ("1 yes, 2 no, 3 ...") and Claude records each one in the
   same file. Nothing exists only in the chat.
3. **Freeze the immovable parts early.** An ADR names what must not change (example: the database schema and the REST contract);
   a conformance suite proves any implementation honours it. Everything else can be replaced.
4. **Small PRs, normal workflow.** Branch, conventional commit, PR, CI, merge. Claude does the git and `gh` work; people
   decide when to push and merge.
5. **Verify against real data.** Recount every number in the docs against the system after data changes. Several wrong
   guesses were caught this way.
6. **Business rules are the owner's call.** Claude proposes; the owner chooses; the choice is recorded with the date.
7. **Keep guardrails on for Claude too.** Rulesets, required checks, a frozen schema (changes only as new numbered files).
8. **Make long sessions survivable.** Context fills up; a summary carries decisions, and the task file is the real memory.
9. **Review docs as code.** Periodic passes check every markdown file against the current state; generate diagrams from
   the source of truth instead of drawing them by hand.
10. **Secrets are handled once and then left alone.** Generate them locally, store them in `.env`, never paste them into
    chat or commits. Roles over a single shared token (read-only, capture, editor, admin) from the start.
11. **Give humans a runbook, not a conversation.** Anything the team does every week (start the stack, back up, restart a
    bot) becomes a script with `start|stop|restart|status|logs|doctor`, documented in one table.

## 6. Prompt shapes that work
- **Start:** context, constraints, "provide a plan", "ask me what is missing".
- **Decide:** "options with a recommendation, then wait for my answer".
- **Execute:** short imperatives once the plan exists: "go", "merge 48", "do A and also C".
- **Check:** "verify this against the database", "list every place that mentions X".
- **Boundaries:** "do not push", "wait for me before merging", "assume the token is safe, do not remind me".
State language rules explicitly: the language of the conversation, the language of the product (bot replies, UI text) and
the language of the docs can all be different. Put that in `CLAUDE.md` so a long session does not drift.

## 7. Things to watch
- Plugins that compress tool output can hide detail; ask for counts and filtered output instead of dumps.
- A required status check that has never run cannot be selected; run it once first.
- Rulesets and classic branch protection are different screens; check which one the repository uses.
- Numbers in docs are claims. Re-verify them whenever data or code changes.
- Shared-service state (a live Discord bot, a production database) is not undone by `git revert`; treat restarts, resets and
  migrations as outward-facing and ask.
- Tests that "pass" while the product is wrong: add one end-to-end check through the real entry point (example: the Discord bot flow
  against the real API in CI).

## 8. Skills and automation, after the playbook is in use
A skill is an instruction file for Claude, not a tutorial for people. Write one only when the same steps appear a third
time. Candidates, from this project's repeated work:
| Candidate | Replaces |
|---|---|
| `ship` | branch, conventional commit, push, PR with template, wait for required checks (merge stays a human call) |
| `doc-sweep` | check every markdown file against current code and data, list stale claims |
| `verify-counts` | recount numbers quoted in docs against the database or API |
| `pr-body` | fill the PR template from the diff and the task id |
Keep each skill small, with the "never do" list at the top (never merge, never push to the default branch).

## 9. Adapting it to your team
| Replace | With |
|---|---|
| "conformance suite" | whatever proves your system works end to end (integration tests, contract tests) |
| ADR 0001 (schema and contract frozen) | your own immovable parts, or none |
| Roles and tokens | your auth model |
| `scripts/session.sh` | your own start/stop/doctor script |
Keep: the files-as-memory idea, small PRs, required CI, the "who may do what" table, the questions file.
