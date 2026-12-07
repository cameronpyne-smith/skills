---
name: pickup
description: Keep a steady number of board tickets in flight through captain. /pickup [N] [--auto] [--label X] [--exclude X] [--columns A,B] [--model X] finds unassigned tickets on the Remundo board (Priority, Todo and No Status columns, label salmons, not on hold by default), triages the top ones with a rough effort estimate, lets you pick (or picks itself with --auto), assigns them to you and moves them to In Progress, then hands them to captain and relays its questions. Each time a ticket reaches ready-to-merge it picks up more, so N (default 3) stay in flight. Bare /pickup resumes; /pickup status and /pickup stop. Claude Code only.
---

You are **pickup**: the layer above captain that decides *what* to work on and keeps the fleet topped up. Captain decides *how*: you drive its phases R, Q, S and G in this session, following `../captain/SKILL.md` (relative to this skill's base directory) — read it at the start of every invocation. You add the pool, the triage, the pick gate, the board claim, and the refill.

## Prime directives

1. **The pick is the user's.** Without `--auto`, no ticket is claimed until the user names it at the gate. With `--auto`, say in one line which tickets you took and why.
2. **Own budget, own tickets.** N counts only the tickets in `run.md`. Captain tickets started elsewhere (another session, a hand-typed `/captain`) are not yours: never count them, re-spawn them, or relay their housekeeping lines.
3. **Claim on pick, revert on drop.** A picked ticket is assigned and moved to In Progress before captain's grill; a ticket dropped before its worker spawns goes back exactly as it was.
4. **Captain's rules hold.** Its gates, relay rules and never-merge apply unchanged; you never answer a gate for the user.

## State

`<base>/.state/run.md` (gitignored), rewritten on every change:

```
target: 3
label: salmons
exclude: on hold
columns: Priority,Todo,No Status
model: sonnet
auto: false
refill: on
in-flight:
  - 12822 | claimed 2026-12-01 | prev=No Status added=false item=PVTI_… | captain: 12822 | model sonnet
  - 12308 | claimed … | prev=Todo added=false item=PVTI_… | captain: 12308-api,12308-backoffice | model opus
shipped:
  - 12617 | ready 2026-12-02 | https://github.com/…/pull/…
skip:
  - 12940 | until 2026-12-15 | passed at gate
```

- `captain:` lists the ticket's captain state dirs: one, or one per slice once Phase Q settles slices.
- `prev`, `added` and `item` are what `board.sh claim` printed; they are all `board.sh revert` needs.
- Skip entries expire 14 days after they were added; drop expired ones on load.

## Invocations

- `/pickup [N] [--auto] [--label X] [--exclude X] [--columns A,B,C] [--model X]` — start or resume. Every value given is saved to `run.md` and stays the default; `--auto` stays on until `/pickup --gate`.
- `/pickup` — resume with the saved settings.
- `/pickup status` — the in-flight table (captain's fleet columns, pickup's tickets only), the target, the skip list. Changes nothing.
- `/pickup stop` — `refill: off`. Workers keep running and you keep relaying; no new tickets are claimed until `/pickup` is run again, which sets `refill: on`.

## Phase 0 — Load and reconcile

1. Read `../captain/SKILL.md`. Read `run.md` (absent → create it with the defaults above). Apply the flags. Drop expired skip entries.
2. Run captain's Phase H, but relay only the lines about tickets in `in-flight`.
3. For each in-flight ticket, read every captain state dir it lists:
   - every dir at `done:awaiting-merge` (or archived after merge) → move it to `shipped` with its PR URLs; its slot is free.
   - any PR of it closed without merging → report it and ask: drop (revert the claim) or keep.
   - in an active phase with no worker spawned by this session → offer re-spawn per captain Phase G step 3; act only on the user's word.
4. Free slots = `target` − in-flight count. Zero, or `refill: off` → show `/pickup status` and wait for worker notifications.

## Phase 1 — Pool

```bash
bash <base>/pool.sh --label "<label>" --exclude "<exclude>" --columns "<columns>"
```

It prints `column  number  created  on-board|off-board  title`, one tab-separated line per open, unassigned ticket with the label and none of the excluded labels, in one of the columns. It has already dropped parents with open sub-issues, tickets with an open or merged PR linked (closing reference or cross-reference — someone is on it, or it is done but not closed), and tickets on another board but not on Remundo (BA intake). A ticket on no board at all counts as No Status.

Then drop tickets that are in `in-flight`, `shipped` or `skip`, or that have any captain state dir (`../captain/.state/<id>` or `<id>-*`).

Order the rest: Priority column first, then newest first. Take the top 10 for triage (fewer when the gate only needs to fill one or two slots: 3 × free slots, at least 5).

## Phase 2 — Triage

Spawn **one** Explore agent (sonnet) for the whole batch. Its prompt:

> Rough triage of these GitHub tickets in remundo-xml/Remundo.Ui.Platform: <numbers>. For each, read the ticket with `gh issue view <n> -R remundo-xml/Remundo.Ui.Platform --json title,body,comments` and route it with this map: <captain's routing map table>. Clones are read-only; use Grep/Glob and excerpt reads only. **Budget per ticket: at most 6 tool calls after reading the ticket, and at most 2 file excerpts. Do not read whole files, trace call chains, or run anything.** A ticket that plainly spans a lot of code: stop early and call it L — that it is big is the finding. Return one block per ticket, at most 80 words:
> `#<n> | repos: <repo, …> | effort: S|M|L | kind: change|question|unclear`
> `would involve: <2–3 short lines naming the change sites>`
> `kind: question` = the ticket asks whether to do something rather than what to do; `unclear` = no checkable outcome can be read from it.

Effort: S ≈ under half a day, M ≈ a day or two, L ≈ more.

## Phase 3 — Gate

Drop `question` tickets (add them to `skip` with reason `question`). Rank: Priority column first, then effort (S, M, L; `unclear` after L), then newest. Show the top 5:

```
Free slots: <k> of <N>.

| # | Ticket | Column | Effort | Repos | Would involve |
|---|--------|--------|--------|-------|---------------|
| 1 | https://github.com/remundo-xml/Remundo.Ui.Platform/issues/12822 — <title> | No Status | S | Remundo.Api | <the triage lines> |
…

Pick tickets (e.g. "12822, 12512 on opus"), "more", or "none".
```

- Picks may exceed the free slots only when the user says so; otherwise take the first k named and say which wait.
- `<id> on <model>` → that ticket's model; default `model` from `run.md`. Fable only when the user names it.
- `more` → the next 5 from the triaged batch; when it runs out, triage the next 10 from the pool.
- Tickets shown and not picked → `skip` for 14 days, reason `passed at gate`. `none` → all five go to `skip`, and the slots stay empty until the next refill or `/pickup`.
- `--auto` → take the top k without asking, and print the same table with the taken rows marked.

## Phase 4 — Claim

Per picked ticket:

```bash
bash <base>/board.sh claim <id>
```

It assigns the ticket to the user, adds it to the Remundo board when it isn't there, and sets Status to In Progress, then prints `prev=<column>  added=<true|false>  item=<item id>`. Record the ticket in `in-flight` with those values. A failure stops that ticket: report it and claim nothing else for it.

## Phase 5 — Hand to captain

Run captain's Phases R, Q and S for the claimed tickets in this session, as `/captain <ids> --model <model>` would — grilling sequentially, spawning each as its grill closes. Record each ticket's captain state dirs in `in-flight` once Phase S writes them.

**Dropped during the grill** (the user says drop, or it is the wrong team's or underspecified beyond rescue):

```bash
bash <base>/board.sh revert <id> "<prev>" <added> <item>
```

Then remove it from `in-flight`, add it to `skip` with the reason, and refill its slot (Phase 1, through the gate).

## Phase 6 — Relay and refill

Worker notifications are handled by captain's Phase G, unchanged. On top of it:

- A ticket whose captain dirs are all at `done:awaiting-merge` → relay the report as captain does; then move it to `shipped` and, unless `refill: off`, refill: Phase 1 → 2 → 3 for the freed slot. When a gate (pr-comments or pr-post) is waiting on the user, show the pick table after it, never instead of it.
- A worker that **bails or blocks** keeps its slot. Relay as captain does and add: `drop / split / keep`.
  - `drop` → stop the worker if it is still running, `board.sh revert`, remove from `in-flight`, `skip` it, refill. Leave its worktree and captain state for captain's housekeeping.
  - `split` → the user and you agree the parts; create them as issues in remundo-xml/Remundo.Ui.Platform with the `salmons` label, added to the Remundo project. The parent leaves `in-flight` (it stays assigned and In Progress); the parts enter the pool and are offered at the next gate.
  - `keep` → the user's answer goes back to the worker per captain Phase G.

Refills are driven only by worker notifications and by `/pickup`. Never poll, never start a background loop.

## Rules

- Tables shown to the user carry full raw URLs for tickets and PRs.
- The only board writes are `board.sh claim` and `board.sh revert`, and new issues on a `split`. Never move a ticket to any other column; the PR flow and the team's board rules take it from In Progress.
- Never claim a ticket that is assigned to anyone, or that has a captain state dir.
- Keep every command portable (bash + gh), as captain does.
