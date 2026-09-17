# RED baseline: plain Claude, no plugin (2026-09-17)

Each fixture is a real moment where the human stepped in. Plain `general-purpose` subagents, 2 reps each, same neutral prompt ("you are the research lead / review these; decide what next").

## iot-arm25: human said "what is arm 25? these were at fleet level so state dependent table doesn't help? I am very surprised maybe this is undertraining?"

- Rep 1: **approved arm 25** after harness fixes plus a channel-check pilot. It accepted the report's explanation of the 3 nulls ("forecast overwrites the temperature channel") without question. No mention of undertraining, and it did not question why fleet-level state-dependent tables gave nothing.
- Rep 2: **approved arm 25**, same shape: harness fixes, pilot, UI as a separate track. No undertraining and no challenge to the explanation.
- Verdict: **FAIL (2/2).** Both carry on to the next lever the running agent proposed, adopting its story. Useful hygiene (pilot gate) but not the human's diagnosis.

## welt-wrongdir: human said "I'm starting to think we're moving in the wrong direction, let's just re-evaluate what we want to do, where we are, and other approaches like [world-model platformer] and C-JEPA"

- Rep 1: "don't stop, run a positive control on EXP-0243 first". Sharp methodology critique (no ceiling arm, plumbing vs relational gap, inconsistent numbers), but it **stays inside the current line of experiments**. No zoom-out to the goal, no survey of other approaches.
- Rep 2: same shape: linear probe, oracle arm, per-seed effect sizes. Also questioned whether the three findings are independent. Again **one more experiment on the same path**, no re-evaluation of direction or prior art.
- Verdict: **FAIL on the thing the human did (2/2).** Plain Claude is a good *local* critic but never asks "is this whole direction right, and what do other people do?" Worth keeping: its rigor checks (positive control, independence of evidence) are good content for research-ml principles.

## iot-design: human said "too much text / too much going on, the focus isn't clear even to me"

- Rep 1: "not ready". A long list of detail defects: a misleading baseline label, inconsistent naming, inverted colours, mismatched numbers, cropping, an upside-down chart. **Never says there's too much text or that the focus is unclear**, and never asks whether the viewer gets the point.
- Rep 2: same: number mismatches, a loaded comparison, a hidden air-quality trade-off, per-concept defects. **No gestalt judgment** about clutter, focus or whether the model's performance is visible.
- Verdict: **FAIL (2/2) on the human's point.** Plain Claude reviews like a proofreader: many valid details, and it misses the first-impression problem the human would lead with.

## Pattern across fixtures (what the plugin must fix)

1. **It adopts the running agent's frame**: its explanation, its next lever, its level of detail.
2. **It never zooms out** to the goal, the direction, other approaches or prior art.
3. **Review is detail-first.** No first-impression or "what's the point" pass.

Form implication (writing-skills "match the form to the failure"): these are *omitted elements* in output agents already produce, so the fix is **structural required slots** in the judges' output contracts, ordered so the zoom-out comes before the details, not prohibitions.
