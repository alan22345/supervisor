# Decision cards

The human reads cards, not transcripts. Each line has one job. No line longer than about 20 words.

**Any card that states a result** (look, drift, decision about a result, final) carries the line `Claim: <the skeptic's "Claim as it stands", word for word>` right after its first line. It comes from the latest skeptic output on that result. If no skeptic has read the result, run one before writing the card. A caveat that changes what the result means is part of that line. It never goes in a parenthesis, a footnote or a later line.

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

## Claim card

Sent when the skeptic returns `BROKEN` (on a step, an audit or the claim check at open), or `UNTESTED` on a claim the final card would rest on. `sv.sh ledger` opens a claim stop and the run waits. Built from the skeptic's sections 2, 3 and 5.

```
CLAIM — <run name>
You'd think: <the skeptic's section 1, word for word>
Actually: <the skeptic's section 5, word for word>
Because: <the one or two section-2 bullets the claim depends on, each with its file:line>
Without <credited part>: <section 3 reading> vs <headline reading>
Options: fix the work to make the claim true | change the claim to what is true | stop
→ reply fix, change (say the new claim) or stop
```

Only the human answers this card, after seeing it. A standing instruction, a night protocol or a self-answer never does. "Change" rewrites the brief's Claim, and only the human writes it.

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
Claim: <the final audit's "Claim as it stands", word for word>
Result: <outcome against the brief's success criteria, with the key number or link>
Auto-approved: <N> gates, <N> reviews, <N> diagnoses — see .supervisor/runs/<slug>/decisions.md
Unverified: <anything no judge could look at, or "nothing">
Suggested principles: <0-2 one-liners, each with its target file>
```
