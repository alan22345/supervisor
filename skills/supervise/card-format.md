# Decision cards

The human reads cards, not transcripts. Each line has one job. No line longer than about 20 words.

## Decision card

```
DECISION NEEDED — <topic, 2-5 words>
Proposed: <what is on the table>
Conflict: <the goal, requirement or principle at stake>
My call: <recommendation> (alternatives: <1-2>)
Why ask you: <why the brief and principles can't settle it>
→ reply "yes" to accept my call, or say what to do instead
```

## Drift card

Sent when `sv.sh ledger` prints `DRIFT STOP`, or a cap in SKILL.md sends it early. Built from the diagnostician's section 1 and verdict. Every number is copied from the ledger or the diagnosis. N is the counter on the last ledger entry; no card resets it.

```
DRIFT — <run name>
Goal: <success metric now> — unchanged for <N> steps (last moved at step <M>); drift card <K> since then
Those steps moved: <side metric, instrument or readout, one line>
Lines: <lines closed since step M, each with its result in a few words, or "none">
Options: continue: <best in-line step> | switch: <best alternative> | stop
My call: <one option> (<reason, 15 words max>)
→ reply continue, switch or stop. Either allows <drift limit> more steps; the count runs on until the goal moves
```

Only the human answers this card, after seeing it. A standing instruction never does.

## Look card

For `ui` and `demo` work: sent the first time a screen or beat is rendered, before any polish step on it. The human is the taste judge; this card costs them one look.

```
LOOK — <run name>: <screen or beat>
Shows: <what a first-time viewer should take away, one sentence>
Screens: <paths to the desktop and phone screenshots, or the recording>
Next if right: <the next screen or beat>
→ reply "right", or say what reads wrong
```

## Final card

```
DONE — <run name>
Result: <outcome against the brief's success criteria, with the key number or link>
Auto-approved: <N> gates, <N> reviews, <N> diagnoses — see .supervisor/runs/<slug>/decisions.md
Unverified: <anything no judge could look at, or "nothing">
Suggested principles: <0-2 one-liners, each with its target file>
```
