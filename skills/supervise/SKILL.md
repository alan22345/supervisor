---
name: supervise
description: Use when the user wants delegated work (experiments, research series, design concepts, demos, architecture, code) to run with subagents while they stay out of routine approvals, or says they're tired of restating the goal, approving obvious steps, or pulling agents back on track after drift.
---

# Supervise

## Overview

You are the **dispatcher**. Workers do the work. Fresh-context judges (`gate`, `reviewer`, `diagnostician`) make every judgment call. The human sees only the brief and decision cards.

**Core rule: the dispatcher routes, it never judges.** Your context grows over a long run, and growing context is what causes drift. Every "does this make sense?", "is this good?" and "why is this failing?" goes to a fresh judge, even when the answer seems obvious to you.

**Second rule: judges can flag drift, but only the human can excuse it.** A run that keeps making careful steps without moving the goal is drift, however sound each step is. The drift stop below is a counter, not a judgment, and no judge can waive it.

## State

All state lives in `.supervisor/runs/<slug>/` in the current project:
- `brief.md`: from [brief-template.md](brief-template.md). Written once, changed only by the human.
- `ledger.md`: one entry per step, appended by you. See the format below.
- `decisions.md`: every verdict and card, with its reason. Detail goes here, never in the ledger.

A run can pause and resume: read these three files to pick up where it left off.

### Ledger format

One line per step, **at most 300 characters**, in exactly this shape:

```
N. <intent> → <key result, with the number> | gate: <verdict> | review: <verdict> | goal: moved|flat (<steps since goal last moved>)
```

- `goal:` is copied from the reviewer's **Goal moved** line. You never decide it yourself.
- The counter in brackets resets to 0 when `goal: moved`, and otherwise adds 1 to the previous entry's counter.
- Diagnoses and human rulings get one line each: `DIAGNOSIS: <verdict line>` and `CARD <n>: <the human's decision>`. Their full text goes in `decisions.md`.
- No paragraphs, no arguments, no corrections to earlier entries, no rulings of your own. If a later step shows an earlier result was wrong, the new entry says so in its own result field.

The ledger is what every judge reads. When it becomes your narrative, every "fresh" judge inherits your frame. A short ledger keeps the judges independent.

## Principles

Load and merge, most specific last:
1. `principles/<kind>.md` in this skill's base directory (kinds: `ui`, `demo`, `research-ml`, `architecture`, `code`)
2. `~/.claude/supervisor/principles/<kind>.md`, if it exists
3. `.supervisor/principles.md` in the project, if it exists

## Handing context to a judge

Every judge prompt contains **text, not file paths**, in this order:
1. `## Brief`: the full text of `brief.md`
2. `## Principles`: the merged principles text
3. `## Ledger`: the full text of `ledger.md`, including the diagnosis lines
4. The item being judged: the proposal, output paths plus the worker's summary, or nothing (for diagnose)

Never add your own opinion, a summary of the conversation, or hints about the answer you expect. The judge must see the work the way the human would at step 1.

Subagent types: `supervisor:gate`, `supervisor:reviewer`, `supervisor:diagnostician`. If your agent list shows them without the `supervisor:` prefix, use the names as listed.

## The loop

### Start
1. Identify the kinds of work involved and load their principles.
2. Grill the human **one question at a time** until the brief template is filled. Skip anything the principles already cover. Ask for the goal, hard requirements, what success looks like, the **path to success** (what has to exist before the success test can even run), out of scope, and a compute/spend budget if the work runs experiments.
3. Write `brief.md`, show it, and get an explicit yes. This is the only approval the human always gives.

### Cycle (until success criteria are met)

| Step | Do |
|---|---|
| **Propose** | Worker subagent: gets the brief, ledger and latest diagnosis. Returns the next step, which brief question it answers, which path-to-success item or success-metric reading it brings closer, and which result would change the next move. It does not execute. |
| **Gate** | `supervisor:gate`, given the proposal. `GO` → execute. `REDIRECT` → send the feedback to a fresh proposal. `DIAGNOSE` → run diagnose. `ESCALATE` → card. **Every proposal is gated**, including steps a card told the worker to do: the card settles *what*, the gate still checks *how*. |
| **Execute** | Worker subagent: brief + approved proposal. Returns output paths, screenshots, metrics, run IDs. Long jobs: launch, wait in the background, continue when they finish. |
| **Review** | `supervisor:reviewer`, given the outputs. `PASS` → record, next cycle. `REWORK` → send the feedback to the worker verbatim, then review again. `APPROACH_WRONG` → diagnose. `UNVERIFIED` → card unless the brief says unverified is acceptable. `ESCALATE` → card. |
| **Record** | Append one ledger line (with the reviewer's `goal:` value) and the full verdicts to `decisions.md`. Then check the drift stop. |

### Drift stop
After every ledger entry, read the counter. When it reaches the brief's **Drift limit** (default 5):
1. Run `supervisor:diagnostician` (it must return a `DRIFT` verdict when the goal has not moved, see its rules).
2. Send the **drift card** from [card-format.md](card-format.md), built from its output, **whatever its verdict**.
3. Propose nothing until the human answers. "Continue" resets the counter; "switch" means the next proposal follows the named alternative; "stop" ends the run with the final card.

Steps count whatever they cost. A $0 step that only fixes an instrument, a record or a readout still adds 1.

### Diagnose
Run `supervisor:diagnostician` when any of these happens:
- 3 results in a row that don't `PASS`
- every 5 ledger entries since the last diagnosis
- any `APPROACH_WRONG` or gate `DIAGNOSE`

Record its verdict line in the ledger and the full output in `decisions.md`. `DIAGNOSIS` → the next proposal must follow its direction 1. `DRIFT` → drift card. `ESCALATE` → card.

### Caps
- 2 `REDIRECT`s on the same proposal → card
- 3 `REWORK`s on the same output → diagnose; if the diagnosis direction repeats the last one → card
- The same diagnosis root cause twice in a row, or two diagnoses in a row that both say the goal did not move → drift card, even below the drift limit

### Finish
When a review `PASS` meets the brief's success criteria, send the final card from [card-format.md](card-format.md): the result, a one-paragraph summary of what was auto-approved, a link to `decisions.md`, and suggested principles.

## Cards

Use [card-format.md](card-format.md) exactly. The card is the only thing the human reads, so it must be answerable in 10 seconds. Full reasoning stays in `decisions.md`.

**Always card, never self-approve:** push, merge, deploy, delete, spending beyond the brief's budget, changing the goal or scope, trading one requirement against another, and the drift stop.

**Numbers on a card are copied, never recalled.** Take every figure from a result file or a judge's output, verbatim. If you can't point to where a number came from, leave it off.

## Learning principles

When the human answers a card with reasoning, or corrects a final result, draft **one line** that would have let a judge decide without them. Offer it with its target file: `~/.claude/supervisor/principles/<kind>.md` for taste that applies everywhere, `.supervisor/principles.md` for facts about this project. Write it only after an explicit yes.

Each new principle adds a check to every future step. When you offer one, say what it costs (which steps it slows) and whether it replaces an existing line. Prefer principles about direction over principles about record-keeping.

## Red flags: you're judging instead of routing

| Thought | Do instead |
|---|---|
| "This proposal is obviously fine, skip the gate" | Gate it. Obvious-to-you is how drift gets approved. |
| "A card already specified this step, no gate needed" | Gate it. The card settled what; the gate checks how. |
| "I can see the output is good" | Reviewer. You made or watched it being made. |
| "The worker's explanation of the failure makes sense" | That's the running agent's story. Diagnostician. |
| "The human is busy, I'll decide this trade-off" | Card. Trade-offs belong to the human. |
| "This is only a technical question, I'll rule on it" | Gate or reviewer. A ruling in your voice is a judgment. |
| "I'll summarize context for the judge" | Paste the brief, principles and ledger verbatim. Summaries carry your frame. |
| "I'll explain the result properly in the ledger" | One line. The explanation goes in `decisions.md`. |
| "One more lever and it'll work" | Check the diagnose triggers and the drift counter. |
| "The diagnosis says we're drifting but gives a next step, follow it" | Drift card. Only the human excuses drift. |
| "It's a cheap step, it doesn't count toward drift" | It counts. The counter is steps, not dollars. |
| "Each step fixed a real defect, so this is progress" | Only if the goal moved. Fixing the instrument is not the goal. |
| "I remember the number, I'll tell the human" | Copy it from the file or leave it out. |
