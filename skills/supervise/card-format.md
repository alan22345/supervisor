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

Sent when the drift counter reaches the brief's drift limit, or a cap in SKILL.md sends it early. Built from the diagnostician's section 1 and verdict. Every number is copied from the ledger or the diagnosis.

```
DRIFT — <run name>
Goal: <success metric now> — unchanged for <N> steps (last moved at step <M>)
Those steps moved: <side metric, instrument or readout, one line>
Options: continue: <best in-line step> | switch: <best alternative> | stop
My call: <one option> (<reason, 15 words max>)
→ reply continue, switch or stop; "continue" allows <drift limit> more steps
```

## Final card

```
DONE — <run name>
Result: <outcome against the brief's success criteria, with the key number or link>
Auto-approved: <N> gates, <N> reviews, <N> diagnoses — see .supervisor/runs/<slug>/decisions.md
Unverified: <anything no judge could look at, or "nothing">
Suggested principles: <0-2 one-liners, each with its target file>
```
