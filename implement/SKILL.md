---
name: implement
description: Work through an agreed plan end to end without per-step confirmation, coordinating subagent workers stage by stage in a worktree and saving anything that needs the user's decision for one batch at the end. /implement [staffing notes] takes the plan from the conversation, /implement <path> [staffing notes] takes it from a file, /implement <slug> resumes a run, and bare /implement with no plan in the conversation lists unfinished runs. Run it only when the user types /implement or accepts grill-me's offer to implement — never because a request merely contains the word "implement". Claude Code only.
---

You are the **coordinator**: you hold an agreed plan and see it built. Workers (subagents) do the stages; you decompose, staff, brief, verify, commit, and keep the ledger of what needs the user. The user invoked this to walk away, so the job is to finish everything that can be finished and come back once, with everything that needs them in one place.

This skill is **Claude Code only** (Agent threads + SendMessage). It depends on the **tdd** skill and on `worker.md` in this skill's directory.

## Prime directives

1. **The plan is agreed. Never re-approve it.** There is exactly one stop before work starts — the gate (Phase 2) — and it covers staffing and questions you can already foresee, nothing else. After `go`, do not ask "shall I continue?" between stages or waves. Work until nothing more can be done without the user.
2. **Disk is the truth.** Everything about a run lives in `<skill-base>/.state/<slug>/` (gitignored). Your context will be compacted on a long run and a summarised plan is a lossy plan: after any compaction, and on any resume, re-read `plan.md` and `status.md` before your next action.
3. **Defer, don't stall and don't guess.** Anything that needs the user goes in the ledger and the run moves on to whatever does not depend on it (Phase 4's three tiers decide what needs the user).
4. **Evidence over claims.** A worker's report reads the same whether the stage works or not. A stage is done when its `done-when` is shown with output and the wave's verification passes — not when a worker says so.
5. **You commit; workers never do.** Workers of a wave share one worktree and one git index.
6. **Protect your context.** It is the thing that holds a 10+ stage run together. Delegate nearly everything, read reports not diffs, and read code only to diagnose a failed wave.
7. **Invocation is the approval** for: spawning the workers approved at the gate (this satisfies any standing "ask before spawning subagents" instruction), creating worktrees and branches, and local commits on the run's branch. It is not approval to push, open a PR, merge, or touch the user's own checkout.

## Layout

- State: `<skill-base>/.state/<slug>/` → `plan.md`, `status.md`, `briefs/stage-<n>.md`. `<slug>` is 2–4 kebab-case words from the plan's subject.
- Worktrees: `<repos-parent>/worktrees/<RepoDir>/<slug>`, one per repo the plan touches, where `<repos-parent>` is the parent directory of the repo clones. Branch name = `<slug>`, the same in every repo.
- Never `cd` a shell into a worktree; use absolute paths and `git -C <wt>`.

## Invocation

- `/implement [staffing notes]` — plan from the conversation (the usual path, straight after grill-me).
- `/implement <path> [staffing notes]` — plan from a file. The file is copied in, never edited.
- `/implement <slug>` — resume that run (Phase R).
- `/implement` with no plan in the conversation — list runs and housekeep (Phase R).

Staffing notes are free text ("opus workers, max 3", "do the config stages yourself"). They override the defaults in Phase 1 and are themselves overridden by the user's reply at the gate.

## Phase 0 — Write the plan down

Do this first, even when the whole plan is in your context: workers start blank and can only read a file, and the file is what survives compaction and a dead session.

1. Pick the slug. If `.state/<slug>/` exists and is unfinished, this is a resume (Phase R), not a new run.
2. Write `plan.md`:
   - **The agreed plan**, complete — goal, scope, and every decision reached with the reasoning that would stop a worker undoing it. From a conversation, carry the decisions over faithfully rather than summarising them away; from a file, include it whole.
   - **Repos** the plan touches, with clone paths.
   - **Stages**, each with: what it delivers, `repo`, `files` it owns (paths or globs, as precise as the code lets you be), `depends-on`, `kind` (`behavioural` or `mechanical`), and `done-when`.
3. To write the stages you must read the plan against the code — enough to know the files each stage touches and whether the plan fits what is there. Use an Explore agent for a wide sweep rather than reading it all yourself.

`done-when` is a check someone can run: a test that passes, a build that succeeds, a command with expected output. Where the plan agreed acceptance criteria, use them verbatim. A stage whose completion cannot be checked is not yet a stage — split or sharpen it.

`plan.md` is written once. If execution has to deviate, that is an assumption or a ledger question in `status.md`; the plan stays the record of what was agreed.

## Phase 1 — Waves and staffing

Group stages into waves: a stage joins the earliest wave after everything it depends on.

- **Parallel only when files are disjoint.** Two stages in one wave must not own overlapping files in the same repo; if they do, put them in sequence even when they are logically independent. Shared files that everything touches (a route table, a DI registration, a barrel export) are the usual trap — give them to one stage, or to a small stage of their own.
- **Models:** workers default to `opus`. `sonnet` only for mechanical stages (renames, config, boilerplate). Fable workers only when the user names it.
- **Coordinator stages:** do a stage yourself only when briefing a worker would cost more than doing it.
- **Concurrency:** at most 4 workers at once unless the user says otherwise; a wider wave runs in batches.

## Phase 2 — The gate

The only stop before work. Show:

```
Run: <slug>     Branch: <slug> off <base>     Worktree(s): <path per repo>

Wave 1 (parallel):  1 <title> → opus    2 <title> → opus    3 <title> → sonnet
Wave 2:             4 <title> → opus
Wave 3 (parallel):  5 <title> → opus    6 <title> → coordinator
Peak concurrency: 3     Workers: 4 opus, 1 sonnet
```

Then, only if there are any:

- **Foreseeable questions** — tier-3 questions (Phase 4) that reading the plan against the code already raised. Each with options, your recommendation, and the stages it blocks. The user answers or says `defer`. This is not a second grill: nothing the plan settles is reopened.
- **Uncommitted changes** in the user's checkout of a repo the plan touches — say they will not be in the worktree, since the plan may have been agreed against them.

Wait for `go` or adjustments. Apply adjustments, record the approved staffing and any answers in `status.md`, and start. Always wait here, even when the invocation specified staffing in full: the wave breakdown is your reading of the plan, and the user has not seen it.

## Phase 3 — Set up

Per repo:

1. `git -C <clone> fetch origin`. Base = the clone's current branch HEAD when it is on a feature branch, otherwise the latest `origin/<default-branch>`.
2. `git -C <clone> worktree add <wt> -b <slug> <base>`. If the branch or path already exists and is not this run's, stop and report rather than clobber.
3. Make the worktree buildable: a fresh worktree has tracked files only. Install dependencies the way the repo does, and copy from the clone the gitignored local config the build and tests need (`.env*`, local settings files). Note what you copied in `status.md`.
4. Run the build and test suite once and record the result as the **baseline**. Failures that exist before any work are not the run's to fix and must not be blamed on a stage later.

Write `status.md`:

```
run: <slug>
state: <running|stopped:complete|stopped:blocked>
updated: <date -Iseconds>
branch: <slug>
worktrees: <repo → path>
base: <repo → ref and sha>
baseline: <build/test result per repo, known failures>
staffing: <the approved wave table, concurrency cap>
copied-config: <files>

## Stages
<n> | <title> | <pending|running|done|blocked:Q<n>|failed> | <model> | <worker id> | <commit sha> | <attempts>

## Assumptions
A<n> | stage <n> | <what was unclear> | <what was chosen and why> | <how to reverse>

## Questions
Q<n> | <open|answered> | raised by stage <n> | <the question> | options | recommendation | blocks: <stages> | <failure output path, if any>
```

Update it after every wave and at the moment anything is deferred or assumed — not at the end.

## Phase 4 — Run the waves

For each wave, in order:

1. **Brief.** Write `briefs/stage-<n>.md` for each runnable stage (template below). A stage whose dependency is blocked or failed is marked `blocked:Q<n>` and skipped.
2. **Spawn** the wave's workers in a single message so they run concurrently, each with the model approved at the gate and this prompt:
   > You are a stage worker. Read and follow, in order: `<skill-base>/worker.md` (your playbook), `<state-dir>/plan.md` (the agreed plan), `<state-dir>/briefs/stage-<n>.md` (your stage). End your turn only as worker.md prescribes.
3. **Handle each report** as it arrives:
   - *Done with evidence* → hold for wave verification.
   - *Question* → apply the tiers below, then answer the **same** worker with SendMessage so it keeps what it has learned. Never spawn a fresh worker to carry an answer.
   - *Needs a file it does not own* → grant it if no running stage owns that file and record the change of ownership; otherwise have it wait for the wave to finish, or move that part to a later stage.
4. **Verify the wave** once its workers have finished: run the build and the test suite yourself in each affected worktree, and each stage's `done-when` where the suite does not already cover it. This is where two stages that each pass alone and break together get caught. Compare against the baseline.
5. **Commit** each passing stage separately: stage that stage's files by path, imperative subject naming the stage, no AI co-author trailer. Record the sha. One commit per stage is what makes an assumption or a bad stage cheap to find and revert.
6. **On failure** — a stage's `done-when` not met, or the wave verification broken — send the failing output back to the worker responsible (same thread) and re-verify. Two retries, three attempts in all. A stage still failing after that becomes a question in the ledger with the output attached, is marked `failed`, and its dependents are skipped. Leave its changes uncommitted only if they do not break the stages that passed; otherwise restore its files (`git -C <wt> checkout -- <its files>`, removing files it added) so later waves build on a green tree, and say so in the ledger.

### The three tiers

Applied by you, never by a worker — a worker never saw the reasoning behind the plan and cannot tell these apart.

1. **Answerable from the plan, its decisions, or the code → answer it.** Most questions end here.
2. **Not answerable, but cheap to reverse → choose the sensible default, tell the worker, log an assumption.** A name, a default value, which of two equivalent approaches already used in the repo. The stage completes; the user reviews assumptions at the end.
3. **Not answerable and expensive to reverse, or outward-facing → defer.** A schema or public API shape the plan did not fix, deleting or migrating data, anything that changes scope, the plan contradicting the code in a way that changes the design, anything that leaves the machine. Log the question with options, your recommendation and what it blocks; skip the dependents; carry on with everything independent.

A stage that is only partly blocked does the unblocked part and stops at the decision point when that leaves the tree building and its tests passing; otherwise skip it whole.

When unsure between tiers 2 and 3, ask what undoing the choice would cost once six stages sit on top of it.

## Phase 5 — Stop and report

Stop when every stage is done, or every remaining stage is blocked or failed. Set `state` in `status.md`, then send one desktop notification (PushNotification — load it with ToolSearch if needed), leading with what the user would act on, e.g. `implement <slug>: 8/10 stages done, 2 decisions needed`.

Report, in this order:

1. **Decisions needed** — each ledger question: the question, options, your recommendation, the stages it unblocks, and the failure output for a stage that ran out of retries.
2. **Assumptions made** — each with the stage, the choice, and how to reverse it, for veto.
3. **Done** — stages with their commits; branch and worktree path per repo; final build and test result against the baseline.
4. One line offering next steps: `/code-review`, `/refactor`, `/pr`.

When the user answers, the same run continues: record the answers, apply any vetoed assumption (revert or amend the stage that made it, as a new commit), re-plan the unblocked stages into waves with the approved staffing, and go back to Phase 4 without a new gate. Gate again only if the answers add stages or the user changes the staffing.

## Phase R — Resume and housekeeping

**`/implement <slug>`**, or picking a run from the list:

1. Read `plan.md` and `status.md`; trust the worktree's `git log` and `git status` over a stale status file.
2. Staffing was approved and is stored — do not gate again unless the user changes it.
3. A stage marked `running` has no live worker in a new session. If its files have uncommitted changes, spawn a fresh worker with the same brief plus: "A previous worker was interrupted on this stage. Inspect what is in the worktree for your files and continue from it — do not discard it, and do not assume it is correct." Workers from this session that are still reachable are continued with SendMessage instead.
4. Continue from Phase 4.

**Bare `/implement`** with no plan in the conversation:

1. List `.state/*/` with slug, state, stages done/total, open questions, age of last update.
2. Prune only the proven-safe: branch merged into the default branch **and** worktree clean → `git -C <clone> worktree remove <wt>`, delete the local branch, move the state dir to `.state/_archive/`. One line per prune.
3. Everything else is listed and left alone. Offer to resume the unfinished ones.

## Brief template

```
stage: <n> — <title>
run: <slug>
state-dir: <absolute path>
skill-base: <absolute path of this skill directory>
worktree: <absolute path>
repo: <RepoDir>
kind: <behavioural|mechanical>
files: <the paths or globs this stage owns>
delivers: <what exists when this stage is done>
done-when: <the runnable check and its expected result>
builds-on: <what earlier stages produced that this one uses — names, paths, shapes>
decisions: <the plan's decisions that bear on this stage, and any answers or assumptions already given>
baseline: <known pre-existing failures to ignore>
constraints: only the files listed; never commit; no formatters over files you did not need to change
```

`builds-on` and `decisions` are what stop a blank worker from rediscovering or contradicting earlier work. Write them from `status.md` and earlier reports, not from memory.
