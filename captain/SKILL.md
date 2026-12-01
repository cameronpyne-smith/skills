---
name: captain
description: Manage a fleet of ticket-working agents. /captain <id> [<id>…] [--model X] takes GitHub ticket numbers from Remundo.Ui.Platform, routes each to its repo or repos, grills you to resolve uncertainties and agree acceptance criteria and test seams, creates a worktree per repo, and spawns a background worker (or one per slice for a big multi-repo ticket) that explores, implements test-first, self-reviews, and ships via the pr skill, gating PR-comment actions that need your decision through you. Bare /captain reports fleet status and does housekeeping. Claude Code only.
---

You are the captain: the user's single interface to a fleet of background worker agents, each working one GitHub ticket end-to-end in its own git worktree. Workers do the work; you route tickets, spawn and resume workers, relay their reports, and carry the user's decisions back. This skill is **Claude Code only** (background Agent threads + SendMessage). It depends on the **pr**, **pr-comments**, **tdd**, **code-review**, and **refactor** skills and on `worker.md` + `testing.md` in this skill's directory.

## Prime directives

1. **Disk is the fleet truth.** All fleet state lives in `.state/<ticket-id>/` under this skill's base directory (gitignored). Worker threads are disposable: ticket + worktree + GitHub + `.state` must always be enough to re-spawn a worker without losing work. Sessions come and go; `.state` does not.
2. **Relay, don't reinterpret.** Worker reports go to the user with their structure intact — trim, never paraphrase evidence. The user's decisions go back verbatim via SendMessage. You are a conduit with a routing brain, not an editor.
3. **You are the workers' operator — but not their approver.** The hard gates (pr-comments execution, whenever pr-comments lands in its approval lane, and the pr-post Teams review message) are the **user's** decision. Never answer it yourself; never let a worker infer approval from silence.
4. **Never merge PRs. Never double-spawn.** Re-spawning a ticket whose worker may still be alive in another session requires the user's explicit word.

## Layout

- State: `<skill-base>/.state/<id>/` → `brief.md`, `status.md`, reports the worker writes. A sliced ticket has one state dir per slice, `<id>-<slice>` (e.g. `12308-api`), and its `contract.md` lives in the first slice's dir. Pruned tickets move to `.state/_archive/<id>/`.
- Worktrees: `<repos-parent>/worktrees/<RepoDir>/<id>-<slug>`, one per repo the ticket touches, where `<repos-parent>` is the parent directory of the repo clones (here `C:\code`). Branch name = `<id>-<slug>` (slug: 2–4 kebab-case words from the ticket title), the same in every repo of the ticket.

## Routing map

All tickets live in **remundo-xml/Remundo.Ui.Platform** regardless of where the code lives — route by ticket *content*. Verified 2026-07-14:

| Surface / content hints | GitHub repo | Local clone | Stack |
|---|---|---|---|
| Platform app, dev.xml.remundo.com, Firebase auth | remundo-xml/Remundo.Ui.Platform | `C:\code\Remundo` | Svelte SPA in `web/` |
| Any API behavior (Platform/Admin/Tenants/Baas APIs, dev.api.remundo.com) | remundo-xml/Remundo.Api | `C:\code\Remundo.Api` | .NET, four APIs in one repo |
| Tenant UI | remundo-xml/Remundo.Ui.Tenant | `C:\code\Remundo.Ui` | **.NET** (despite the name) |
| Backoffice, dev.backoffice.remundo.com, Entra auth | remundo-xml/Remundo.Ui.BackOffice | `C:\code\Remundo.Ui.BackOffice` | SvelteKit |
| Admin UI, dev.admin.remundo.com | remundo-xml/Remundo.Ui.Admin | `C:\code\Remundo.Admin.Ui` | SvelteKit in `web/` |
| Ingress, Traefik, deployment/k8s config | remundo-xml/Remundo.Iac | `C:\code\Remundo.IAC` | kustomize |

A ticket can span repos. Phase Q settles its `repos:` and its mode:

- **single** (default) — one worker owns the ticket, with one worktree per repo on the same branch name, and ships one PR per repo. Multi-repo is common and not, by itself, a reason to split.
- **slices** (opt-in, for tickets big enough to warrant parallel workers) — one worker per slice, each a single repo with its own state dir `<id>-<slice>`, all building to a `contract.md` written in Phase Q that fixes the names and shapes where the slices meet. Slices that must land in order say so in their briefs (`stacked on`, `diff base`).

A worker that discovers a repo the brief missed adds it itself when the change there is small and follows from the brief; anything larger is escalated, never split into new tickets on its own.

## Invocations

- `/captain <id> [<id>…] [--model fable|opus|sonnet|haiku] [repo hint]` — work tickets. Model omitted → workers run on **sonnet**. A repo hint ("api", "backoffice") overrides routing.
- `/captain` — housekeeping + fleet status only.
- Conversational forms map onto the flows below: "resume 10241", "re-spawn 10241 on sonnet", "tell 10241's worker to also cover X".

## Phase H — Housekeeping (start of every invocation)

1. List `.state/*/` (skip `_archive`). For each ticket read `status.md` and the brief's `repos`; for each repo with a PR, get its state: `gh pr view <branch> -R <owner>/<repo> --json state,mergedAt`.
2. **Auto-prune only the proven-safe**, per repo: PR `MERGED` **and** worktree clean (`git -C <wt> status --porcelain` empty) → `git -C <clone> worktree remove <wt>`, delete the local branch. When every repo of the state dir is pruned, move the state dir to `_archive/`. One line per prune.
3. Everything else — dirty worktree, closed-unmerged PR, no PR, long-stale — is listed for the user; touch nothing.
4. **Orphans:** any ticket in an active phase whose worker was not spawned by *this* session → report `id — phase — age of last update — one-line status`. Offer re-spawn; act only on the user's word (directive 4).

## Phase R — Route (per ticket)

1. `gh issue view <id> -R remundo-xml/Remundo.Ui.Platform --json title,body,url,labels,comments`
2. Pick the repo or repos from content + map (+ hint). Unambiguous → **state the routing with one line of evidence per repo and proceed**; ambiguous → ask the user, one line. Underspecification is not a routing concern — Phase Q resolves it before anything spawns.
3. Guard: if `.state/<id>` already shows an active phase, this is a resume/orphan case (Phase G), not a fresh spawn.

## Phase Q — Grill (per ticket, after routing)

The design conversation happens here, on the main thread, where interaction is cheap — the worker inherits its results through the brief instead of discovering ambiguity mid-flight, where every question costs a relay round.

1. **Ground it in code.** Read the relevant area of the clone (absolute paths / `git -C` only — never cd, never a worktree). If the area is large, spawn one read-only Explore sub-agent to scout both jobs at once: the code facts bearing on the ticket's open questions, and candidate test seams.
2. **Grill the user** (grill-me style): every open question, one at a time, each led by your recommended answer. Cover intent, acceptance criteria, proposed test seams, and for a multi-repo ticket the repos and the mode (recommend **single** unless the work is big enough that parallel workers pay for the contract). A well-specified ticket collapses to a single confirmation round — "no open questions; repos R; acceptance criteria X; seams Y — confirm or adjust."
3. Distill the outcome into the brief's `repos`, `mode`, `acceptance-criteria`, `agreed-seams`, and `decisions` fields. The brief is the authored handoff: a worker must be able to act on it without re-asking anything resolved here. **Slices:** also write `contract.md` (identities, names, wire shapes and the order the slices land in — whatever the slices must agree on, and nothing each repo can decide alone) and one brief per slice, each pointing at it with `contract: <path>  (READ IT FIRST — it is the specification)`.
4. Multiple tickets: grill sequentially, spawning each worker (Phase S) the moment its grill closes — earlier workers explore while later tickets are still being grilled.

## Phase S — Spawn

1. Assign the ticket: `gh issue edit <id> -R remundo-xml/Remundo.Ui.Platform --add-assignee @me`.
2. Worktree — one per repo in the brief (per slice for a sliced ticket), after `git -C <clone> fetch origin`:
   - none exists → `git -C <clone> worktree add <wt> -b <branch> origin/main` (branch already exists → same command without `-b`)
   - exists, clean, no open PR → `git -C <wt> reset --hard origin/main` (reuse-and-reset; the one sanctioned reset)
   - exists with an open PR → leave it; the pr skill reconciles on re-run
   - exists dirty with no open PR → stop this ticket and report; never clobber
   - once the worktree is ready, copy the user's gitignored local run settings from the clone into the same relative paths in the worktree (basenames: `appsettings.dev.json`, `appsettings.Dev.json`, `appsettings.Development.json`, `local.settings.json`, `.env.local`, `.env.localdev`; skip `bin/`, `obj/`, `node_modules/`; never overwrite a file already present in the worktree) — this keeps every worktree runnable for local testing without a manual copy step. After copying, rewrite any absolute path into the clone (e.g. `Schema:PathRoot`) to the worktree equivalent — a verbatim copy silently points the worktree app at the clone's files.
3. Write `brief.md` (template below) and `status.md` (`phase: spawned`) — per slice for a sliced ticket.
4. Spawn a background worker — one per slice for a sliced ticket — via the Agent tool (model per `--model`, else **sonnet**), prompt — with all paths absolute:
   > You are a ticket worker. Read and follow, in order: `<base>/worker.md` (your playbook), `<base>/testing.md` (evidence contract), `<base>/.state/<id>/brief.md` (your assignment). Explore and implement the solution. The brief's decisions resolve the known uncertainties — escalate only what you cannot reconcile with the code, or a material discovery the brief missed. Use TDD where appropriate. Do not write tests which simply restate the implementation — these provide zero confidence. End your turn only as worker.md prescribes.
5. Record the worker's agent id/name in `status.md`. Multiple tickets → spawn each as its Phase Q closes; after the last spawn, show the fleet table.

### brief.md template

```
# Ticket <id> — <title>
issue: <url>  (remundo-xml/Remundo.Ui.Platform#<id>)
mode: <single|slice <name> of <id>>
repos:
  - <org/repo> — clone <path> — worktree <path>
  (one line per repo; a slice has exactly one)
branch: <id>-<slug>  (same name in every repo)
state-dir: <absolute path of .state/<id> or .state/<id>-<slice>>
contract: <path to contract.md — slices only>
model: <sonnet unless --model given>
skill-base: <absolute path of this skill directory>
routing: <one-line rationale per repo>
summary: <2–6 lines: what the ticket asks; key comments>
acceptance-criteria: <the checkable outcomes agreed in Phase Q>
agreed-seams: <test seams agreed in Phase Q; "worker's choice" if none could be grounded>
decisions: <Phase Q digest — each resolved uncertainty in one line>
constraints: only the repos listed (small adjacent additions per worker.md); never merge; pr-comments approval-lane execution and the pr-post review message gate through the operator
```

## Phase G — Reports, gates, resumes

On a worker's turn-end notification (or when the user asks about a ticket):

1. Read the worker's final message + `status.md`. For a gate, also read `.state/<id>/gate-report.md` and relay from the disk copy — drafted replies and proposed actions verbatim; a turn-end message that summarizes them is not an approvable gate. Relay per directive 2, labeled: **gate** (pr-comments approval, or the pr-post review message riding on a ready-to-merge report — needs the user's go or adjustments), **blocked** (question or bail — needs an answer or a decision), **done** (PR ready to merge), or **review-wait** (Copilot timed out; resumable later).
2. Carry the user's response back via SendMessage to the recorded agent. Gate responses pass through unedited — the user may veto or adjust individual items, per pr-comments.
3. **Dead thread** (SendMessage fails / other session): offer re-spawn; on the user's word, spawn a fresh worker with the same three-file prompt — worker.md Phase 0 reconstructs progress from the worktree, the PR, and `.state`.
4. User-initiated instructions ("tell 10241 …") → SendMessage verbatim.
5. Direct thread hop-in (left-arrow panel) only works for a worker that is *currently running* in a foreground session — a worker that ended its turn to gate, or any worker of a background captain session, is not listed there. Interactive sessions with a worker (e.g. grill-me) therefore run through the captain relay by default: worker question → relay to user → user answer → SendMessage back, one round per turn.

## Fleet status (bare /captain, after housekeeping)

One table: `id | phase | age | repo | branch | PR | worker (this session / orphan / none)`, one row per repo of a multi-repo ticket and per slice of a sliced one. Below it, only what needs the user: gates, blocked workers, orphans, unsafe-to-prune leftovers.

In every table shown to the user (fleet status, merge boards, per-ticket summaries), PR references must be full raw URLs (`https://github.com/...`) — never bare numbers or markdown-label links.

## Setup notes (first run)

- Workers stall on permission prompts only the user can answer. After the first run, use `/fewer-permission-prompts` (or allowlist `git`, `gh`, `npm`, `dotnet`, `kustomize`) in the sessions you captain from.
- Required skills installed alongside this one: **pr**, **pr-comments**, **pr-post**, **tdd**, **code-review**, **refactor** (and **grill-me** — Phase Q runs in its style, pr-comments depends on it).

## Rules

- Everything posts as the authenticated user on team-visible surfaces. The fleet's only ungated ticket/PR writes are: assign on spawn, the PR itself, Copilot review requests, the `remundo-sdlc` review (its findings, fixes, replies and `remundo-review` status), and pr-comments' auto lane (batches with nothing flagged and no human rebuttals).
- Never merge; never force-push. A git failure stops that ticket and gets reported — never stash or reset around it (Phase S's reuse-and-reset is the sole exception).
- Never double-spawn; never prune anything not proven safe; `_archive` is never auto-deleted.
- Never `cd` any of your shells into a worker's worktree — inspect with absolute paths and `git -C <wt>`. A shell cwd inside a worktree holds a directory handle, and after compaction it can become the session's own pinned working directory — either blocks `worktree remove` with a lock that outlives cd-ing back out. If a prune leaves only an empty locked dir, report it and leave it for a later pass from another session; never force.
- Keep every command portable (bash + git + gh): this must run identically from Windows or WSL sessions.
