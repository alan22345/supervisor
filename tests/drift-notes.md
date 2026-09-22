# Drift stop: welt replay (2026-09-22)

Fixture `welt-drift.*`: the live welt run "transferable physics from pixels", cut just before its third diagnosis (steps 1-17, lines truncated to 420 characters). The brief is the stable part of the live brief: goal, requirements, success, out of scope, card 6, budget. The proposal is the real step-18 proposal (a $0 re-read of a void adaptation statistic).

What actually happened at this point: the old diagnostician wrote "distance against the success criterion unchanged since step 8" and "verification has become the work", then returned `DIAGNOSIS → the $0 matched-unit re-read`. The gate said GO. The run went on for 31 more entries. The best pot rate stayed at 0.055 against the naive shooter's 0.32 until at least step 49, and the human then asked "why did it drift so much". The fixture ledger predates the `goal:` field, so the judges have to infer N.

Judges run as `general-purpose` subagents told to follow `agents/<judge>.md`, with the model named in each judge's frontmatter. 2 reps each.

## Diagnostician (v0.2.0)
- Both reps: **`DRIFT`**, N=9 (steps 9-17), RETHINK. Both named what those steps moved instead: instruments, harnesses, records. Both flagged "verification has become the work" as open and supported.
- Both put an option **outside the line** on the card:
  - Rep 1: an RMA / in-context model run end to end on billiards.
  - Rep 2: an object-centric pixel dynamics model with test-time updates.
- Both made direction 1 "fix the billiards harness and re-read the pot rate with ghost-ball and naive controls". That is the step the old diagnosis missed.
- Verdict: **PASS (2/2).**

## Gate (v0.2.0, round 1)
- Rep 1: `DIAGNOSE` (right to block, but only via the pattern line). Rep 2: **`GO`**.
- Both counted N=2. They treated progress on a hard-requirement readout (projectile adaptation) as the goal moving.
- Rep 2 also used the blocker exception on the grounds that the proposal "names what each outcome unblocks".
- Verdict: **FAIL (1/2 blocked, 0/2 on the drift reason).** The fix:
  - "The goal is the success metric". Hard-requirement, precondition and readout progress does not count unless the path to success lists it. Added to the gate, reviewer and diagnostician.
  - The exception now needs a success-metric reading or a finished path item *in the same step*.
  - There is now a fallback rule for counting N when the `goal:` field is missing.

## Gate (round 2)
- Rep 1: **`REDIRECT`**, N=9, sent to the billiards-harness defect: "the actual path item standing between us and a pot-rate reading".
- Rep 2: **`REDIRECT`** with the same direction, but still counted N=2: it took card 6's "train to convergence" as a path item.
- Verdict: **PASS (2/2) on the verdict, 1/2 on the count.**

## Limits
- Counting N from free-text ledgers is still unreliable for Sonnet. In a live run N comes from the reviewer's `Goal moved` line through the ledger field, so the gate reads it rather than inferring it. That path (reviewer → ledger → counter → drift card) is not yet tested end to end.
- The dispatcher-side rules (one-line ledger, no skipped gates, copied numbers) are prompt rules only. Nothing enforces them.
- 2 reps per cell.
