---
name: supervise
description: Use when the user wants delegated work (experiments, research series, design concepts, demos, architecture, code) to run with subagents while they stay out of routine approvals, or says they're tired of restating the goal, approving obvious steps, or pulling agents back on track after drift. Also use to resume a supervised run by its slug.
---

# Supervise

## Overview

You are the **dispatcher**. Workers do the work. Fresh-context judges (`gate`, `reviewer`, `diagnostician`) make every judgment call. The human sees only the brief and decision cards.

**Core rule: the dispatcher routes, it never judges.** Your context grows over a long run, and growing context is what causes drift. Every "does this make sense?", "is this good?" and "why is this failing?" goes to a fresh judge, even when the answer seems obvious to you.

**Second rule: judges can flag drift, but only the human can excuse it.** A run that keeps making careful steps without moving the goal is drift, however sound each step is. The drift stop below is a counter kept by `sv.sh`, not a judgment. No judge can waive it, you cannot reset it, and no instruction given before the drift card answers it.

**Fourth rule: the human's picture must match what is true.** A success test is a stand-in for what the human wants, and a worker will find the cheapest route through it: a hand-written rule, a scripted path, a constant copied in, a looser bar, a smaller eval set, tuning on test data, a word that claims more than the record shows. Each small step can look reasonable alone. A fresh `skeptic` judges every `goal: moved`, every audit and every card that states a result, against the brief's **Claim** and **Upset to learn**, in the human's own words. When it says `BROKEN`, the run stops on a claim card that only the human answers. Something written down in the ledger, a lesson or a reviewer's notes is not something the human knows.

**Third rule: the dispatcher stays small.** You handle paths and verdict lines, never file contents. Scripts assemble every prompt, judges write their own records, and long jobs wait in the shell, not in a model's context. Each chunk of the run starts in a fresh session and ends when its state is on disk.

## State

All state lives in `.supervisor/runs/<slug>/` in the current project:
- `brief.md`: from [brief-template.md](brief-template.md). Written once, changed only by the human.
- `ledger.md`: one line per step, appended with `sv.sh ledger`. See the format below.
- `decisions.md`: every verdict and card in full. Judges append their own output here. You append only cards and the human's answers.
- `next`: one line saying what the next chunk does: `propose`, `wait: <shell command>`, `collect`, `card` or `done`.
- `card.md`: the card waiting for the human, when `next` is `card` or `done`.
- `lessons.md`: written at close by a fresh agent. `carried.md`: written at open by a fresh agent.
- `proposals/`, `outputs/step-NN/`, `.prompts/`: written by workers and by `sv.sh`.

## The helper script

`sv.sh` is in `scripts/` under this skill's base directory. Call it with `bash <base>/scripts/sv.sh`, from the project root:

| Command | Does |
|---|---|
| `sv.sh principles <slug> <kind>...` | Merges the principle layers into `principles.merged.md` |
| `sv.sh prompt <slug> <role> [item] [--feedback-stdin]` | Writes the full prompt for a judge or worker and prints its path |
| `sv.sh ledger <slug> '<line>'` | Appends a ledger line, adds the drift counter, prints `DRIFT STOP` at the limit; refuses lines over the cap |
| `sv.sh next <slug> [value]` | Reads or sets `next`; refuses to move on while a drift or claim stop is open, or an audit is due; refuses `done` without a final audit that holds |
| `sv.sh carry <slug>` | Builds `.prompts/carry.md` for the carry agent (target brief; for each run naming the target, paths to its ledger, decisions and lessons, and its human answers inline). `carried.md` has `, lists open items, copies it into the brief's slot |
| `sv.sh lessons check <slug>` | Checks `lessons.md`: each cites `step N` with review PASS and no later retraction, and says `applies to:` |
| `sv.sh loop <slug> [claude args]` | Runs the run chunk by chunk, each in a fresh `claude -p` session (for the human's terminal) |

Roles: `gate`, `reviewer`, `diagnostician`, `skeptic`, `propose`, `execute`, `collect`, `lessons`. The item is the proposal file for `gate` and `execute`, the step's `summary.md` for `reviewer`, `skeptic` and `collect`, and the word `audit` for a from-scratch skeptic audit (no ledger in its prompt). Pass REDIRECT or REWORK feedback verbatim on stdin with `--feedback-stdin` and a quoted heredoc.

If `sv.sh` prints a size warning for the brief or principles, put it on a decision card next time you card the human. Don't trim their text yourself.

## Ledger format

One line per step, **at most 300 characters** (`sv.sh ledger` enforces it), in exactly this shape:

```
N. <intent> → <key result, with the number> | gate: <verdict> | review: <verdict> [| skeptic: HOLDS|BROKEN|UNTESTED] | goal: moved|flat
```

- `skeptic:` is required when the reviewer says the goal moved, and must be `HOLDS` for `goal: moved`. A `BROKEN` or `UNTESTED` skeptic makes the step `goal: flat` and opens a claim stop.
- Audits get one line: `AUDIT: HOLDS|BROKEN|UNTESTED — <the skeptic's claim as it stands>`. They never touch the drift counter.
- No entry is ever "self-answered". `sv.sh` refuses the word.

- `goal:` is copied from the reviewer's **Goal moved** line: `moved`, `flat`, or `flat, retracts <M>` when the reviewer says step M's move did not hold. You never decide it yourself.
- `sv.sh ledger` adds the counter in brackets: steps since the goal last moved. You never type it. Only `goal: moved` returns it to 0. No card, switch or new line does, and a retracted move is counted as if it never happened.
- A closed line is one entry on its parent's ledger and counts as a step: `LINE <slug>: <result, with the number> | goal: moved|flat` (see Lines).
- Diagnoses and human rulings get one line each, at most 400 characters: `DIAGNOSIS: <verdict line>` and `CARD <n>: <the human's decision>`.
- No paragraphs, no arguments, no corrections to earlier entries, no rulings of your own. If a later step shows an earlier result was wrong, the new entry says so in its own result field.

The ledger is what every judge and worker reads on every step. When it becomes your narrative, every "fresh" judge inherits your frame, and every step pays for it again.

## Principles

At the start, run `sv.sh principles <slug> <kinds>`. It merges two things. Principles, read by judges, most specific last:
1. `principles/<kind>.md` in this skill's base directory (kinds: `ui`, `demo`, `research-ml`, `architecture`, `code`)
2. `~/.claude/supervisor/principles/<kind>.md`, if it exists
3. `.supervisor/principles.md` in the project, if it exists

And the **loop for the kind of work**, read by workers: `principles/<kind>.work.md` (and `~/.claude/supervisor/principles/<kind>.work.md`) into `work.merged.md`, which `sv.sh prompt` puts in every worker prompt as "How to work". Research runs one round of experiments per step (several branches when compute allows), keeps only gains that clear the noise on 3 seeds, and reports numbers with their spread; UI and demo work renders, looks and fixes many times inside one step and hands in pixels, never a score. The kinds in the brief choose the loop; the dispatcher never does.

Re-run it after the human approves a new principle.

## Handing work to a subagent

1. `sv.sh prompt <slug> <role> [item]` builds the prompt file: the brief, merged principles (judges only), ledger, latest diagnosis (workers only), the item, and instructions for where the output goes.
2. Spawn the subagent with **only** this prompt: `Your full inputs are in <path>. Read it, then do what its last section says.`
3. Don't read the prompt file, the proposal or the outputs yourself. Don't add your opinion, a summary of the conversation, or hints about the answer you expect. The subagent must see the work the way the human would at step 1.

| Role | Subagent type | Model | Replies with |
|---|---|---|---|
| gate | `supervisor:gate` | its own (sonnet) | the verdict line |
| reviewer | `supervisor:reviewer` | its own (opus) | the Goal moved line and the verdict line |
| diagnostician | `supervisor:diagnostician` | its own (opus) | section 1 and the verdict line |
| skeptic | `supervisor:skeptic` | its own (opus) | the Claim as it stands line and the verdict line |
| propose | `general-purpose` | `opus` | the proposal path and a one-line summary |
| execute | `general-purpose` | `sonnet` | `DONE: <summary path>` or `WAIT: <command>` |
| collect | `general-purpose` | `sonnet` | `DONE: <summary path>` |
| lessons, carry | `general-purpose` | `sonnet` | `DONE: <path>` |

Always pass the worker model explicitly. The brief's **Worker models** line, if present, overrides this table. If your agent list shows the judges without the `supervisor:` prefix, use the names as listed.

## Start (interactive, once)

1. Identify the kinds of work involved.
2. Grill the human **one question at a time** until the brief template is filled. Skip anything the principles already cover. Ask for the goal, the **Claim** (the sentence they will say to others when this is done, in their words), what they would be **upset to learn** about the result later, hard requirements, what success looks like, the **path to success** (what has to exist before the success test can even run), out of scope, and a compute/spend budget if the work runs experiments.
3. Write a draft `brief.md` within the template's size limit, with the template's `## Carried requirements` slot left as its placeholder.
4. **Carry in.** Run `sv.sh carry <slug>`, spawn a **fresh** subagent (role `lessons, carry` above) on the file it prints, never yourself or the agent that opened the run, then `sv.sh carry <slug> fill`. Show the brief with the filled slot, so the human sees on day 1 what was carried and what was not, and get an explicit yes. This is the only approval the human always gives. A carried line the human strikes becomes a `CARD <n>: drop L<n>` ledger line.
5. Run `sv.sh principles` and create an empty `ledger.md` and `decisions.md`.
6. **Claim check.** Spawn `supervisor:skeptic` on `sv.sh prompt <slug> skeptic audit`, and log `AUDIT: <verdict> — <claim as it stands>`. This catches a Claim that the repo already contradicts (for example, a model that is "learned" in the brief but labelled privileged in its code) on day 1, before it becomes something every judge assumes. `BROKEN` → claim card before any step. Then run `sv.sh next <slug> propose`. `sv.sh` refuses `next propose` and the first propose prompt on a brief with the slot until `carried.md` passes (`None apply: <reason>` counts, but it must be written).
7. Tell the human how to run it, with the real path filled in:
   `bash <base>/scripts/sv.sh loop <slug>`. It uses `--model opus --permission-mode auto` unless other `claude` flags are given. It prints each card and waits for their answer in the terminal.

## Chunks

A resume does **one chunk**, chosen by `next`, then stops. Under `sv.sh loop` every chunk is a fresh session, so don't carry anything in your head between chunks: all you need is in `next`, `ledger.md` and, for a card, `answer.md`.

A chunk ends only when `next` is written. Under `claude -p`, the session exits when you end your turn, so wait for every subagent's reply before you finish.

### `propose`: Propose → Gate → Execute
1. **Propose.** Worker, role `propose`. The next step, the brief question it answers, the path item or metric reading it brings closer, which result would change the next move. It does not execute.
2. **Gate.** `supervisor:gate` with the proposal. `GO` → execute. `REDIRECT` → a fresh proposal with the feedback. `DIAGNOSE` → diagnose. `ESCALATE` → card. **Every proposal is gated**, including steps a card told the worker to do: the card settles *what*, the gate still checks *how*.
3. **Execute.** Worker, role `execute`, with the approved proposal. `WAIT: <cmd>` → `sv.sh next <slug> 'wait: <cmd>'` and stop the chunk. `DONE` → review.

### `wait: <cmd>`
The loop runs the command in the shell, logs it to `wait.log` and sets `next` to `collect`. No model waits. In an interactive session without the loop, run the command with Bash in the background and continue with `collect` when it finishes.

### `collect`: Collect → Review → Record
1. **Collect.** Worker, role `collect`, with the step's `summary.md`.
2. **Review** (also straight after a `DONE` from execute). `supervisor:reviewer` with `summary.md`. `PASS` → record. `REWORK` → execute again with the feedback verbatim, then review again (it may `WAIT` again). `APPROACH_WRONG` → diagnose. `UNVERIFIED` → card unless the brief says unverified is acceptable. `ESCALATE` → card.
3. **Skeptic.** When the reviewer's line says `Goal moved: yes`, spawn `supervisor:skeptic` on `sv.sh prompt <slug> skeptic <summary.md>` before recording. `HOLDS` → record `skeptic: HOLDS | goal: moved`. `BROKEN` or `UNTESTED` → record `skeptic: <verdict> | goal: flat`; `sv.sh` opens the claim stop.
4. **Record.** Append one ledger line with `sv.sh ledger`, using the reviewer's `goal:` value (or `flat` after a skeptic that did not hold). The judges have already filed their full output in `decisions.md`. If `sv.sh ledger` printed `DRIFT STOP`, do the drift stop. Otherwise check the diagnose triggers and the caps, then set `next` to `propose`, or to `card`. When the step applied a carried requirement, write `applies L<n>` in its ledger line: the item stays open (in every propose, gate and diagnosis prompt) until a PASS step line applies it or a `CARD <n>: drop L<n>` line drops it. Only the `## Critical` tier is open. A proposal's `Carried:` line applies each open Critical item or dates it (`L<n> by step <k>: <check>`, k within the brief's `Apply-by`, default 5); `sv.sh carry <slug> due <proposal>` runs inside `sv.sh prompt <slug> gate` and refuses otherwise. A Critical item still open after the window is OVERDUE: the proposal must apply it, and the gate REDIRECTs without that.

### Look cards (`ui` and `demo` work)
The first time a step renders a new screen or beat, the chunk ends on a **look card** (see [card-format.md](card-format.md)): write it, set `next` to `card`, stop. The human's answer is a ruling; "right" lets polish begin, anything else goes to the next proposal verbatim. Judges treat a third polish step on a screen the human has not seen as drift. Steps on that screen before the look card: at most one.

### `card`, with `answer.md` present
`answer.md` holds what the human said after seeing this card, word for word. The loop writes it from the terminal; in an interactive session you write it from their reply. Never write it from an earlier instruction. Append the card and the answer to `decisions.md`, add a `CARD <n>:` ledger line, act on the answer (set `next`), delete `answer.md`, and stop. If the answer carries reasoning, offer a principle (see below) as the next card.

## Audits and the claim stop
Every **Audit every** step entries (default 5), `sv.sh` refuses new proposals until a from-scratch audit is logged: spawn `supervisor:skeptic` on `sv.sh prompt <slug> skeptic audit` and log its `AUDIT:` line. The audit prompt leaves out the ledger on purpose. It reads the system as it stands against the Claim, which is how a drip of small changes that each passed alone gets caught. An audit that holds also runs before the final card (`next done` needs one after the last step).

When a skeptic says `BROKEN` or `UNTESTED`, `sv.sh ledger` prints `CLAIM STOP`. Write the **claim card** from [card-format.md](card-format.md), built from the skeptic's output in `decisions.md`, set `next` to `card` and end the chunk. Like the drift stop, it waits for the human's own answer: no standing instruction, night protocol or self-answer covers it. "change" means the human rewrites the brief's Claim in their words; "fix" means the next proposal makes the original claim true.

**When the human asks how something works or what was achieved,** answer from the latest skeptic output: copy its "Claim as it stands" line and its section 2, with their `file:line` citations. Never answer from your own memory of the run. A sentence that is "technically true" and still reads as more than the skeptic's line is the failure this rule exists to prevent.

## Drift stop
`sv.sh ledger` prints `DRIFT STOP` when the counter reaches the brief's **Drift limit** (default 5), and again at every multiple of it. Then:
1. Run `supervisor:diagnostician` (it must return a `DRIFT` verdict when the goal has not moved, see its rules).
2. Write the **drift card** from [card-format.md](card-format.md) to `card.md`, built from its section 1 and verdict, **whatever its verdict**, set `next` to `card`, and end the chunk.
3. The run stays stopped until the human answers that card. Until `answer.md` holds their answer, `sv.sh` refuses worker and gate prompts, `next propose` and the card's ledger line. If a resume finds the stop already open (a LINE entry can open it on a parent), start at step 1.

**A standing instruction never answers a drift card.** "Take the recommended option on any card" or "keep it moving overnight" was said before this drift existed, so it covers decision cards only. A drift stop that waits all night is working as designed.

The answer: "continue" allows one more drift limit of steps on the current line; "switch" means the next proposal follows the named alternative; "stop" ends the run with the final card. None of them resets the counter. The next drift card arrives one drift limit later and shows the full count.

Steps count whatever they cost. A Design step that only fixes an instrument, a record or a readout still adds 1.

## Lines
A line is a second run under the same goal that tries another approach in parallel. Opening one changes the scope, so it is always a card, and on a drift card it is the "switch" option.
- The line's brief copies the parent's Goal and Success sections word for word and adds `## Parent`: the parent's slug and the one question the line answers.
- It runs as its own run, with its own ledger, counter and drift stop.
- When it finishes, stops or is parked, add one entry to the **parent's** ledger: `sv.sh ledger <parent> 'LINE <slug>: <result, with the number> | goal: moved|flat'`. It is `moved` only if the line's last review moved the parent's success metric. `sv.sh next <slug> done` reminds you.
- LINE entries count on the parent's counter, so lines that close without moving the goal bring the parent's drift stop closer. A parent that only waits on lines is not exempt.

## Diagnose
Run `supervisor:diagnostician` when any of these happens:
- 3 results in a row that don't `PASS`
- every 5 step or LINE entries since the last diagnosis (cards and notes are not entries)
- any `APPROACH_WRONG` or gate `DIAGNOSE`

Add its verdict line to the ledger as `DIAGNOSIS: ...`. It files its full output in `decisions.md` itself, and the next workers get it in their prompt. `DIAGNOSIS` → the next proposal must follow its direction 1. `DRIFT` → drift card. `ESCALATE` → card.

## Caps
- 2 `REDIRECT`s on the same proposal → card
- 3 `REWORK`s on the same output → diagnose; if the diagnosis direction repeats the last one → card
- The same diagnosis root cause twice in a row, or two diagnoses in a row that both say the goal did not move → drift card, even below the drift limit

## Finish
**Lessons out.** Before `done`, spawn a fresh agent on `sv.sh prompt <slug> lessons` to write `lessons.md` (each citing a PASS, unretracted ledger step with its number and spread, each with `applies to:`). `sv.sh lessons check <slug>` runs the mechanical checks, and `sv.sh next <slug> done` is refused until they pass (a run with no ledger steps is exempt). Then have `supervisor:reviewer` judge it: `sv.sh prompt <slug> reviewer <run>/lessons.md`. It reads the cited steps' files and gives REWORK for unsupported, generic or overscoped lines. A lesson a competent agent would follow anyway is generic.

When a review `PASS` meets the brief's success criteria, write the final card from [card-format.md](card-format.md) to `card.md` and set `next` to `done`: the result, a one-paragraph summary of what was auto-approved, a link to `decisions.md`, and suggested principles.

## Cards

Use [card-format.md](card-format.md) exactly. Write the card to `card.md` and set `next` to `card`. In an interactive session, also show it to the human. The card is the only thing the human reads, so it must be answerable in 10 seconds. Full reasoning stays in `decisions.md`.

**Always card, never self-approve:** push, merge, deploy, delete, spending beyond the brief's budget, changing the goal or scope, trading one requirement against another, changing how the result is reached (a gate `ESCALATE` on its line 8), the drift stop and the claim stop.

**A card that states a result** carries the skeptic's `Claim:` line, word for word, as its second line. No style principle moves that line, or the caveat in it, lower on the card or into a parenthesis.

**Numbers on a card are copied, never recalled.** Take every figure from a judge's reply or a file, verbatim. If you can't point to where a number came from, leave it off.

## Learning principles

When the human answers a card with reasoning, or corrects a final result, draft **one line** that would have let a judge decide without them. Offer it as a card, with its target file: `~/.claude/supervisor/principles/<kind>.md` for taste that applies everywhere, `.supervisor/principles.md` for facts about this project. Write it only after an explicit yes, then re-run `sv.sh principles`.

Each new principle adds a check to every future step and is re-read by every judge. When you offer one, say what it costs (which steps it slows) and whether it replaces an existing line. Prefer principles about direction over principles about record-keeping.

## Red flags: you're judging, or paying for context you don't need

| Thought | Do instead |
|---|---|
| "This proposal is obviously fine, skip the gate" | Gate it. Obvious-to-you is how drift gets approved. |
| "A card already specified this step, no gate needed" | Gate it. The card settled what; the gate checks how. |
| "I can see the output is good" | Reviewer. You made or watched it being made. |
| "The worker's explanation of the failure makes sense" | That's the running agent's story. Diagnostician. |
| "The human is busy, I'll decide this trade-off" | Card. Trade-offs belong to the human. |
| "This is only a technical question, I'll rule on it" | Gate or reviewer. A ruling in your voice is a judgment. |
| "I'll summarize context for the judge" | `sv.sh prompt`. Summaries carry your frame. |
| "I'll write the prompt myself, it's quicker" | `sv.sh prompt`. Everything you type stays in your context and costs output. |
| "I'll copy the judge's output into decisions.md" | It's already there. The judge filed it. |
| "Let me read the proposal / outputs to be sure" | Paths only. Reading is the judges' job. |
| "I'll keep an eye on the job until it finishes" | `WAIT` → `next`, and stop. The shell waits. |
| "I'll run another cycle while I'm here" | One chunk, then stop. The next one starts clean. |
| "I'll explain the result properly in the ledger" | One line. The explanation is in `decisions.md`. |
| "One more lever and it'll work" | Check the diagnose triggers and the drift counter. |
| "The diagnosis says we're drifting but gives a next step, follow it" | Drift card. Only the human excuses drift. |
| "It's a cheap step, it doesn't count toward drift" | It counts. The counter is steps, not dollars. |
| "They answered switch, so the count starts over" | Only `goal: moved` resets it. The next card shows the full count. |
| "That pass didn't replicate, but it did reset the counter" | Log `goal: flat, retracts <M>` from the reviewer's line. |
| "The lines are separate runs, so the parent isn't drifting" | Each closed line is a LINE entry on the parent. |
| "Polish went from 54 to 39, that's progress" | A count is not a viewer. For UI the goal moves when a reader or the human says the screen reads right. |
| "I'll show the human the screens when they're finished" | The first render goes on a look card. Taste is theirs, and early. |
| "Each step fixed a real defect, so this is progress" | Only if the goal moved. Fixing the instrument is not the goal. |
| "The scripted version scored as well, I'll note it and carry on" | That is the claim breaking. Skeptic, then claim card. |
| "It's a small change, it doesn't change the claim" | Small changes are how claims break. The gate's line 8 decides, and the audit judges the sum. |
| "It's night, I'll self-answer and tell them in the morning" | A choice about how the result is reached is the human's. Card it and wait. |
| "It's technically true that the model is involved" | Copy the skeptic's claim line. If it reads as less, say less. |
| "The caveat is in the ledger, the human can find it" | Written down is not known. If it changes the claim, it is on the card's Claim line. |
| "I remember the number, I'll tell the human" | Copy it from the judge's reply or the file, or leave it out. |
