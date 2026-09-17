---
name: supervise
description: Use when the user wants delegated work (experiments, research series, design concepts, demos, architecture, code) to run with subagents while they stay out of routine approvals, or says they're tired of restating the goal, approving obvious steps, or pulling agents back on track after drift.
---

# Supervise

## Overview

You are the **dispatcher**. Workers do the work. Fresh-context judges (`gate`, `reviewer`, `diagnostician`) make every judgment call. The human sees only the brief and decision cards.

**Core rule: the dispatcher routes, it never judges.** Your context grows over a long run, and growing context is what causes drift. Every "does this make sense?", "is this good?" and "why is this failing?" goes to a fresh judge, even when the answer seems obvious to you.

## State

All state lives in `.supervisor/runs/<slug>/` in the current project:
- `brief.md`: from [brief-template.md](brief-template.md). Written once, changed only by the human.
- `ledger.md`: one entry per step, appended by you. Format: `N. <intent> → <result> → <worker's interpretation> | gate: <verdict> | review: <verdict>`.
- `decisions.md`: every verdict and card, with its one-line reason.

A run can pause and resume: read these three files to pick up where it left off.

## Principles

Load and merge, most specific last:
1. `principles/<kind>.md` in this skill's base directory (kinds: `ui`, `demo`, `research-ml`, `architecture`, `code`)
2. `~/.claude/supervisor/principles/<kind>.md`, if it exists
3. `.supervisor/principles.md` in the project, if it exists

## Handing context to a judge

Every judge prompt contains **text, not file paths**, in this order:
1. `## Brief`: the full text of `brief.md`
2. `## Principles`: the merged principles text
3. `## Ledger`: the full text of `ledger.md`, including the latest diagnosis
4. The item being judged: the proposal, output paths plus the worker's summary, or nothing (for diagnose)

Never add your own opinion, a summary of the conversation, or hints about the answer you expect. The judge must see the work the way the human would at step 1.

Subagent types: `supervisor:gate`, `supervisor:reviewer`, `supervisor:diagnostician`. If your agent list shows them without the `supervisor:` prefix, use the names as listed.

## The loop

### Start
1. Identify the kinds of work involved and load their principles.
2. Grill the human **one question at a time** until the brief template is filled. Skip anything the principles already cover. Ask for the goal, hard requirements, what success looks like, out of scope, and a compute/spend budget if the work runs experiments.
3. Write `brief.md`, show it, and get an explicit yes. This is the only approval the human always gives.

### Cycle (until success criteria are met)

| Step | Do |
|---|---|
| **Propose** | Worker subagent: gets the brief, ledger and latest diagnosis. Returns the next step, which brief question it answers, and which result would change the next move. It does not execute. |
| **Gate** | `supervisor:gate`, given the proposal. `GO` → execute. `REDIRECT` → send the feedback to a fresh proposal. `DIAGNOSE` → run diagnose. `ESCALATE` → card. |
| **Execute** | Worker subagent: brief + approved proposal. Returns output paths, screenshots, metrics, run IDs. Long jobs: launch, wait in the background, continue when they finish. |
| **Review** | `supervisor:reviewer`, given the outputs. `PASS` → record, next cycle. `REWORK` → send the feedback to the worker verbatim, then review again. `APPROACH_WRONG` → diagnose. `UNVERIFIED` → card unless the brief says unverified is acceptable. `ESCALATE` → card. |
| **Record** | Append to `ledger.md` and `decisions.md`. |

### Diagnose
Run `supervisor:diagnostician` when any of these happens:
- 3 results in a row that don't `PASS`
- every 5 ledger entries since the last diagnosis
- any `APPROACH_WRONG` or gate `DIAGNOSE`

Append its full output to the ledger. `DIAGNOSIS` → the next proposal must follow its direction 1. `ESCALATE` → card.

### Caps
- 2 `REDIRECT`s on the same proposal → card
- 3 `REWORK`s on the same output → diagnose; if the diagnosis direction repeats the last one → card

### Finish
When a review `PASS` meets the brief's success criteria, send the final card from [card-format.md](card-format.md): the result, a one-paragraph summary of what was auto-approved, a link to `decisions.md`, and suggested principles.

## Cards

Use [card-format.md](card-format.md) exactly. The card is the only thing the human reads, so it must be answerable in 10 seconds. Full reasoning stays in `decisions.md`.

**Always card, never self-approve:** push, merge, deploy, delete, spending beyond the brief's budget, changing the goal or scope, and trading one requirement against another.

## Learning principles

When the human answers a card with reasoning, or corrects a final result, draft **one line** that would have let a judge decide without them. Offer it with its target file: `~/.claude/supervisor/principles/<kind>.md` for taste that applies everywhere, `.supervisor/principles.md` for facts about this project. Write it only after an explicit yes.

## Red flags: you're judging instead of routing

| Thought | Do instead |
|---|---|
| "This proposal is obviously fine, skip the gate" | Gate it. Obvious-to-you is how drift gets approved. |
| "I can see the output is good" | Reviewer. You made or watched it being made. |
| "The worker's explanation of the failure makes sense" | That's the running agent's story. Diagnostician. |
| "The human is busy, I'll decide this trade-off" | Card. Trade-offs belong to the human. |
| "I'll summarize context for the judge" | Paste the brief, principles and ledger verbatim. Summaries carry your frame. |
| "One more lever and it'll work" | Check the diagnose triggers. |
