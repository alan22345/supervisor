# Supervisor: design

**Date:** 2026-09-17
**Status:** Draft, awaiting review
**Origin:** Extracted from auto-agent's review/rework loop. Auto-agent's server, queue, DB and integrations are deliberately left behind.

## Problem

When work is handed to Claude subagents (designs, research experiments, architecture, code), the human spends their time on three low-value but unavoidable jobs:

1. **Restating the goal and the obvious.** For example: "keep the UI simple", "a demo needs an aha moment", "if this architecture fit the problem someone would have done it already".
2. **Common-sense approvals.** Reading hard-to-follow LLM reasoning just to answer "does this make sense? yes, go".
3. **Pulling the work back on track.** In long experiment series, roughly 3 of 30 proposals are good, and they cluster at the start. The good ones that come later follow the human reading past failures, finding *why* they fail, and restating that failure so Claude understands it.

Auto-agent's reviewer does not help, because it checks the diff against the item description and is told explicitly not to judge. It never holds the goal, the hard requirements or what success looks like, and it never looks at the running result.

## Goal

A Claude Code plugin that anyone can install locally. It acts as the human's stand-in: it carries the goal, applies standing principles, approves common-sense steps, looks at real outputs, diagnoses failing series, and interrupts the human only with short decision cards.

### Success criteria

- The human states the goal once per task (in the brief) and each standing principle once ever.
- Routine approvals never reach the human. Every one of them is auditable in `decisions.md`.
- On replayed real experiment ledgers, the diagnostician reaches the human's actual diagnosis (or one as sharp) without the human's input.
- On a live experiment series, human interventions per experiment drop compared with the unsupervised baseline.

### Non-goals (v1)

The auto-agent server, Slack/Linear intake, schedules, team dashboards, a `--watch` mode that shows every critique, and hooks that enforce the checks.

## Design principles

- **Judgment runs in fresh context.** Drift comes from a growing context in which the latest results crowd out the goal. Every judgment (gate, review, diagnose) runs in a fresh subagent that reads only the brief, the principles, the ledger and the item being judged, never a transcript.
- **The dispatcher does not judge.** The main session only routes. This matters because the main session's context is the one that grows.
- **Diagnosis matters more than filtering.** Good proposals follow a good diagnosis, so diagnosing failing series is the supervisor's core job.
- **Anything unverified is labelled unverified.** If the reviewer cannot look at the output (for example, no browser tool), it says so and does not guess.

## Platform constraint

A Claude Code subagent runs to completion and cannot pause for approval. It also cannot start its own subagents. Therefore the main session is always the dispatcher, and every gate sits *between* subagent runs.

## Components

```
supervisor/                         # repo root = plugin root
├─ .claude-plugin/plugin.json       # plugin manifest (+ marketplace.json)
├─ skills/supervise/
│  ├─ SKILL.md                      # dispatcher protocol
│  ├─ brief-template.md
│  ├─ card-format.md
│  └─ principles/                   # shipped defaults, one file per kind of work
│     ├─ ui.md
│     ├─ demo.md
│     ├─ research-ml.md
│     ├─ architecture.md
│     └─ code.md
├─ agents/
│  ├─ gate.md
│  ├─ reviewer.md
│  └─ diagnostician.md
├─ tests/                           # scenario fixtures + baseline/with-plugin runs
└─ docs/specs/
```

### Principles: three layers, most specific wins

1. Plugin defaults (`skills/supervise/principles/*.md`). They live inside the skill because a skill always knows its own base directory; a plugin-root path is not reliably known to subagents.
2. User: `~/.claude/supervisor/principles/*.md`, the human's taste across all projects.
3. Project: `.supervisor/principles.md`, repo-specific facts and rules (e.g. "the model is trained offline").

Seed content for the defaults:

- **ui.md:** simple, modern, easy to use; one clear focus per screen; no walls of text.
- **demo.md:** it must have an aha moment, and the key result must be visible within seconds.
- **research-ml.md:** do a prior-art check ("if this fit, would someone have done it already?"); ask whether the result is a training artifact, whether we are under- or over-training, whether the training setup is correct, and whether the data is good; check that the method meets online-learning or adaptation requirements if the brief has them.
- **architecture.md:** it must satisfy every hard requirement; name the specific requirement it breaks.
- **code.md:** works end to end; fixes the root cause, not the symptom.

### Per-run state

```
.supervisor/runs/<slug>/
├─ brief.md       # goal, hard requirements, what success looks like, out of scope
├─ ledger.md      # one line per step: hypothesis/intent → result → meaning for goal
└─ decisions.md   # every gate/review verdict and card, with a one-line reason
```

**Handing context to judges:** the dispatcher reads the brief, the merged principles and the ledger, and passes them *as text* in each judge's prompt. Judges do not locate files themselves, so they see exactly what the dispatcher gave them.

## Loop

### 1. Start: `/supervise <task>`

1. Classify the kinds of work involved and load the matching principle files.
2. Grill the human one question at a time, skipping anything the principles already cover.
3. Write `brief.md`. **The human approves the brief.** This is the only guaranteed human gate.

### 2. Cycle (until the brief's success criteria are met)

| Step | Actor | Input | Output |
|---|---|---|---|
| Propose | worker | brief, ledger, latest diagnosis | next action, which goal question it answers, what result would change the next move |
| Gate | `gate` (fresh) | brief, principles, ledger, proposal | `GO` / `REDIRECT: <why>` / `ESCALATE: <card>` |
| Execute | worker | brief, approved proposal | outputs: paths, screenshots, metrics, run IDs |
| Review | `reviewer` (fresh) | brief, principles, outputs | `PASS` / `REWORK: <feedback>` / `APPROACH_WRONG: <why>` / `ESCALATE` |
| Record | dispatcher | verdicts | a line in `ledger.md` and an entry in `decisions.md` |

After a diagnosis, a proposal must follow one of the diagnosis's directions or it is redirected.

**How the reviewer checks outputs, by kind of work:**
- **UI/demo:** run the app, take screenshots, look at them. Is the focus clear? Is there an aha moment? With no browser tool, report `unverified`.
- **Experiments:** compare metrics against the success criteria, then apply the research-ml checklist.
- **Architecture/plans:** check each hard requirement and name any it breaks.

**Long-running jobs:** the worker launches the job and returns a run ID. The dispatcher waits in the background, and review starts when the job completes.

### 3. Diagnose (`diagnostician`, fresh)

**Triggers:** 3 results in a row that don't pass; every 5 ledger entries; or any `APPROACH_WRONG`.

**Input:** brief, principles, full ledger.

**Output:**
- the shared root cause across the failures
- that failure restated plainly against the goal
- 1–3 new directions, ranked by what they would tell us, each tied to the goal

If every direction would change the goal or a hard requirement, it sends the human a card.

### 4. Caps and mandatory escalation

- 2 redirects on the same proposal → card.
- 3 rework rounds on the same output → diagnose; if the diagnosis finds nothing new → card.
- Any irreversible or outward-facing action (push, merge, deploy, delete, spending money or cloud compute) → card, every time.
- A change to the goal or scope, a trade-off between requirements, or something the brief can't answer → card.

### 5. Finish

A final card with: the result against the success criteria, a one-paragraph summary of what was auto-approved (with a link to `decisions.md`), and suggested principle additions.

## Decision card

```
DECISION NEEDED — <topic>
Proposed: <one line>
Conflict: <which goal/requirement/principle, one line>
My call: <recommendation + alternative directions>
Why ask you: <why the brief/principles can't settle it>
[ yes, my call ]  [ other: ___ ]
```

Cards must be answerable in about 10 seconds. The full reasoning lives in `decisions.md`, never in the card.

## Learning principles

When the human answers a card or corrects a final result, the supervisor drafts a one-line principle and offers it for the right layer (user or project). For example:

> Add to research-ml.md: *if the architecture needs online adaptation, reject offline-only training*? [y/n]

Principles are written only after the human confirms, because they are the human's files.

## Testing

Skills are tested like code: a failing baseline first, then the plugin.

| Test | Fixture | Pass condition |
|---|---|---|
| Diagnostician | 2–3 real ledgers (e.g. from `iot-apartment-simulator`) truncated just before the human's intervention | Reaches the human's diagnosis or an equally sharp one |
| Gate | Proposals the human rejected (drift, architecture misfit) mixed with ones they approved | `REDIRECT` on rejected ones with the right reason; `GO` on approved ones |
| Reviewer | The design-concept round judged "too much text, focus unclear" | `REWORK` naming the focus/clarity problem |
| Principle learning | A card answered with a new rule | A sensible one-line principle is offered and applied on the next run |

Each test runs first with plain Claude (it should fail the way the human observed) and then with the plugin. Final validation is one live experiment series, counting human interventions.

The fixtures are chosen from real history and confirmed by the human before tests are written.

## Distribution

A standalone repo that doubles as a plugin marketplace:

```
/plugin marketplace add <org>/supervisor
/plugin install supervisor
```

It needs no server, credentials or database. The browser check uses whatever browser tool the user already has.

## Open risks

- **The dispatcher skips checks late in a long run.** Mitigation: the dispatcher protocol is kept short and mechanical. If this shows up in the live validation, add a `SubagentStop` hook to enforce the checks (v2), after verifying what that hook can actually enforce.
- **The diagnostician explains failures at the surface level, like the worker does.** The replayed-ledger tests measure exactly this. If it fails, iterate on the diagnostician prompt and the research checklist before building anything else.
- **Knowledge only the human has cannot be inferred.** By design this goes out as a card, then into a principle, so it is asked for only once.
