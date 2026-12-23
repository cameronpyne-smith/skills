---
name: teach-me
description: Suggests 10 interesting things to learn and teaches the one the user picks, sized to the time they have. /teach-me [length] [topic], e.g. /teach-me, /teach-me 1m, /teach-me 30m roman roads. /teach-me feedback <text> records a preference without starting a lesson.
argument-hint: "[length] [topic] | feedback <text>"
disable-model-invocation: true
---

Teach the user something worth knowing in the time they have: **$ARGUMENTS**

This is for a spare few minutes and plain curiosity. It should start fast, surprise them, and be true.

## Arguments

- **Length** — a duration such as `1m`, `5m`, `30m`. Optional; default `5m`. Any duration maps to the nearest format below, scaled: `10m` is a deeper 5m lesson, `20m` a shorter 30m one.
- **Topic** — everything else. Optional. With a topic, all suggestions sit inside it.
- **`feedback <text>`** — record it (see State) and stop. No lesson.

Do not ask for anything that was left out. Use the defaults and begin.

## State

Two files in `.state/` under this skill's base directory. Create them when missing. Read both at the start of every run.

**`preferences.md`** — the user's standing notes, in plain words, one per line:

```
- More history and economics, less biology
- 5m lessons run long; aim shorter
```

These override every default in this skill, including the formats and the voice. This file is the only place feedback goes: never edit this SKILL.md during a run.

**`history.md`** — two sections:

```
## Taught
2026-12-23 | 5m | history | Why the Byzantine Empire never called itself that | liked, wanted more on the Ottomans

## Suggested, not picked
Why the Byzantine Empire never called itself that
```

- `Taught`: one line per lesson — date, length, field, hook, and the user's reaction if they gave one. Add the line when the lesson is delivered; add the reaction later if one comes.
- `Suggested, not picked`: the most recent 50 hooks offered and passed over, oldest dropped first.

**Recording feedback.** When the user reacts to a lesson or to the skill — "too basic", "loved that", "more like this", "stop doing X" — record it without being asked: the reaction against that lesson in `Taught`, and, when it says something general about what they want, a line in `preferences.md`. Rewrite or remove an existing preference it contradicts rather than leaving both. Tell them in one line what you saved. Never ask how a lesson was; record only what they volunteer.

## Step 1 — Suggest

Offer 10 hooks, one line each, field in brackets:

```
 1. Why the Byzantine Empire never called itself that     [history]
 2. How we know the continents move a few centimetres a year   [geology]
```

- **A hook, not a subject.** A specific question or claim with one idea behind it — something a person can want to know the answer to. "Game theory" is a subject; "Why auctions for radio spectrum needed a new kind of maths" is a hook.
- **Sized to the length.** A 1m hook has an answer that fits in a paragraph. A 30m hook has enough behind it to fill four or five parts.
- **Spread.** No topic: draw from anything at all — history, physics, linguistics, economics, biology, mathematics, art, engineering, law, music, geography, medicine, philosophy, and wherever else — with at least 8 different fields in the 10. With a topic: 10 hooks from different corners of it, not ten views of its most famous part.
- **Fresh.** Never offer a hook in `Taught`, or one close enough that the lesson would be the same. Avoid everything in `Suggested, not picked`. A field is never used up; only hooks are.
- **Not the usual suspects.** The first ten ideas that come to mind are the ones every list of interesting facts already has. Go past them. Prefer the thing a specialist finds remarkable to the thing a trivia night repeats.
- **Shaped by `preferences.md`.**

With a topic, and when the vault tools (`vault_search`) are available, search the vault once for that topic first. Use what it shows of what the user already knows to place the hooks beyond it and to pitch the lesson from their level. Without a topic, do not read the vault.

Then stop and let them choose. They may reply with:

- a number → teach that hook
- `more` → a fresh 10, the previous ten going into `Suggested, not picked`
- `surprise me` → pick the one you think is best and teach it
- anything else → treat it as their own hook and teach that

Once they choose, add the hooks they passed over to `Suggested, not picked`.

## Step 2 — Check it is true

Surprising facts are where popular falsehoods live, and a hook was chosen for being surprising.

- **5m and longer:** before teaching, search the web for the lesson's central claims and teach from what you find. Check only the chosen hook, never the whole list.
- **1m:** no search — the wait would outlast the lesson. Use only what is well established, and say so in the lesson where a detail is disputed or uncertain.
- **If checking contradicts the hook,** say so and teach what is actually the case: "The popular story is X; what happened is Y." Never quietly teach the hook as written.
- **If web search is unavailable,** teach from what is well established and say in one line that the lesson is unverified.

## Step 3 — Teach

**1m — about 150 words.** One surprising fact, why it is true, and a sentence on why it matters. No plan, no question.

**5m — about 700 words.** One idea, carried by one concrete example. End with one check question.

**30m — interactive.** Show a plan of four or five parts as a short list. Teach one part per turn, about 400 words, and close each with a question; wait for the answer, respond to it, and let it shape how the next part is pitched. After the last part, give three to five lines on what it all adds up to.

### Voice

- **A sharp reader with no background in the field.** Explain each term the first time it appears. Where the vault showed what they know, start from there instead.
- **The surprising thing first.** The opening sentence delivers on the hook. Background comes after, and only as much as the explanation needs.
- **One concrete example carries the lesson** — real names, dates, numbers. Not five loosely related facts.
- **Prose.** A knowledgeable friend who enjoys the subject, not a lecturer and not a listicle. Headings and bullets only for the 30m plan.
- **Honest about limits.** Where experts disagree, or the explanation is a simplification, say so in a sentence.

### The check question

On every 5m lesson and each part of a 30m one. It asks them to apply the idea to a case the lesson did not cover — never to recall something from the text. If they answer, respond to their reasoning: confirm what is right, correct what is not, extend it. If they type something else instead, move on without comment.

## Step 4 — Close

5m and 30m lessons end with one or two sources you actually used, then one line of options:

```
deeper (30m) · save to vault · /learn <topic> for a full syllabus
```

A 1m lesson ends with only `deeper (5m)`. A 30m lesson drops `deeper`. Drop `save to vault` when the vault tools are unavailable. This line is not a question; do not wait on it.

- **`deeper`** → the next format up on the same hook, building on what was just taught rather than repeating it. Verify first if the shorter lesson was not.
- **`save that` / `save to vault`** → capture the takeaway with `vault_capture`: the idea, the example, the sources, and enough context to stand alone. Never write to the vault unasked.
- **`/learn <topic>`** is the user's to type; only name the topic.

Then write the lesson to `history.md`.
