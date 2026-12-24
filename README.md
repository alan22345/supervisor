# supervisor

A Claude Code plugin that stands in for you while subagents do the work.

It holds your goal, applies your standing principles, approves the common-sense steps, looks at the real outputs, and diagnoses experiment series that start to drift. It interrupts you only with short decision cards.

Use it for any delegated work: experiment series, research, design concepts, demos, architecture, code.

## Why

Left alone over a long run, Claude drifts. Good proposals cluster at the start. Later ones build on the last result, not on the goal, and failures get explained away one experiment at a time. The usual fix is a human who keeps restating the goal, approving obvious steps, and reading back through the failures to find out *why*. This plugin does that job with judges that start from fresh context and see only the brief, the principles and the ledger, never the long transcript.

## Install

```
/plugin marketplace add alan22345/supervisor
/plugin install supervisor@supervisor
```

Restart Claude Code after installing.

## Use

```
/supervise run the next round of causal-controller experiments
```

1. **Brief.** It asks you questions one at a time (goal, the claim you'll make when it's done, what you'd be upset to learn, hard requirements, what success looks like, out of scope, budget) and writes `.supervisor/runs/<slug>/brief.md`. You approve it once.
2. **Loop.** Workers propose, the `gate` judge approves or redirects, workers execute, and the `reviewer` judge looks at the actual output. The `diagnostician` judge steps in after repeated failures, every 5 steps, or when the approach looks wrong. The `skeptic` judge reads the code behind every "goal moved" and audits the whole system from scratch every 5 steps and before the final card. Its question is whether the result is what you'd believe from the card, or whether something you wouldn't assume does the work: a scripted path, copied-in constants, a looser bar, tuning on the test data. If it is the second, the run stops on a claim card only you can answer.
3. **Cards.** You're asked only about trade-offs, goal changes, anything the brief can't answer, and anything irreversible or over budget:

```
DECISION NEEDED — arm 25
Proposed: tune the forecaster (arm 25) before the fleet run
Conflict: wins must be attributable to causal structure
My call: redirect → table-swap ablation first (alternatives: stop arm 25)
Why ask you: it changes the campaign plan
→ reply "yes" to accept my call, or say what to do instead
```

Everything it approved on its own is logged in `.supervisor/runs/<slug>/decisions.md`.

After you approve the brief, run the loop in a terminal:

```
bash <plugin>/skills/supervise/scripts/sv.sh loop <slug>            # defaults: --model opus --permission-mode auto
bash <plugin>/skills/supervise/scripts/sv.sh loop <slug> --model sonnet --permission-mode auto
```

Each chunk of the run (propose → gate → execute, or collect → review → record) runs in a **fresh** `claude -p` session, so the dispatcher's context never grows. Long jobs wait in the shell, not in a model. Cards are printed in the terminal, and the loop waits for your answer.

4. **Drift stop.** Every ledger entry records whether the goal moved, as judged by the reviewer, and `sv.sh` keeps the count of steps since it last did. At the brief's drift limit (default 5), and again at every multiple of it, the run stops and you get a drift card: continue, switch to the diagnostician's best alternative, or stop. Cheap steps count too: a run of careful instrument fixes that never reaches the goal is still drift.

   The stop holds until you answer it yourself:
   - **No one else can answer it.** No judge can waive it, and a standing instruction such as "take the recommended option on any card" does not cover it. `sv.sh` refuses to build worker prompts or move the run on until your answer is on file.
   - **Nothing resets the count but the goal moving.** "Continue" and "switch" each buy one more drift limit of steps. The next card shows the full count.
   - **A move that did not hold is taken back.** When a later step shows an earlier result failed to replicate, the reviewer retracts it and the count runs from the last move that still stands.
   - **Parallel lines count against their parent.** A second run opened under the same goal reports back as one entry on the parent's ledger when it closes, and that entry is a step.

```
DRIFT — transferable physics
Goal: best pot rate 0.055 vs naive 0.32 — unchanged for 10 steps (last moved at step 8); drift card 2 since then
Those steps moved: the adaptation readout and harness units
Lines: none
Options: continue: $0 matched-unit re-read | switch: slot model + online least-squares head | stop
My call: switch (ten instrument steps, no model result on the success test)
→ reply continue, switch or stop. Either allows 5 more steps; the count runs on until the goal moves
```

5. **The loop fits the work.** The brief's kinds of work pick not only the judges' principles but how a worker goes about one step. Research runs one experiment per step and reports numbers. UI and demo work renders, looks and fixes many times inside a step, hands in before/after screenshots rather than a score, and puts the first render of every screen in front of you on a look card before any polish. A defect count going down is not the goal moving; a viewer saying the screen reads right is.

## Token use

A long run is mostly re-reading. v0.3.0 keeps that small:

- **Fresh dispatcher per chunk.** All state is on disk (`brief.md`, `ledger.md`, `decisions.md`, `next`), so nothing needs to stay in a session.
- **Scripts, not typing.** `sv.sh prompt` assembles every judge and worker prompt from the files. Judges append their own full output to `decisions.md` and reply with only their verdict lines.
- **Early compaction.** The loop sets `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=60`, so a long worker compacts at 60% of its context window, not near the end. On 1M-context models that is still 600k tokens; set `CLAUDE_CODE_AUTO_COMPACT_WINDOW` (tokens) too if you want a smaller window.
- **Long jobs wait in the shell.** Execute workers launch a long job, reply `WAIT: <command>`, and exit. The loop runs the command, then a fresh `collect` worker gathers the results.
- **Explicit worker models.** Propose on opus, execute and collect on sonnet, unless the brief's **Worker models** line says otherwise. Proposals are capped at 300 words, summaries at 200.
- **Input budgets.** Every judge and worker re-reads the brief, principles and ledger each step. `sv.sh` warns above 6 KB for the brief or principles, refuses ledger lines over 300 characters, and tells subagents not to call memory-recall tools.

## Principles

These are the things you'd otherwise say every time: "keep the UI simple", "a demo needs an aha moment", "is this undertraining?". Three layers, most specific wins:

| Layer | Path | For |
|---|---|---|
| Defaults | `skills/supervise/principles/{ui,demo,research-ml,architecture,code}.md` | Shipped with the plugin |
| Yours | `~/.claude/supervisor/principles/<kind>.md` | Your taste, in every project |
| Project | `.supervisor/principles.md` | Facts about this project ("the model is trained offline") |

When you answer a card with reasoning, the supervisor offers to turn it into a one-line principle so you never have to say it again.

## Tests

`tests/` holds real moments where a human stepped in on a long agent run, plus the results of plain Claude (baseline) and of the plugin's judges on each one. See `tests/baseline-notes.md` and `tests/green-notes.md`.
