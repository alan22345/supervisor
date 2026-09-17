# GREEN: with the plugin's judges (2026-09-17)

Judges run as `general-purpose` subagents told to follow `agents/<judge>.md`, with the fixture brief, principles and ledger as inputs. 2 reps each.

## Diagnostician: iot-arm25, round 1
- Both reps: **RETHINK, don't approve arm 25.** Both argued the forecaster-first design bypasses the causal table, so no table or forecaster arm can test the causal claim. Both flagged **aggregation** ("medians zero everywhere; effect should be in the cells where causal and correlational disagree"), which is close to the human's "these were at fleet level so the state-dependent table doesn't help?". Both proposed positive controls.
- **Missed: undertraining (0/2)**, the human's explicit hypothesis, even though the agent definition says "always consider" it. The list was optional prose, so it got skipped.
- Verdict: **PARTIAL.** Direction fixed; the specific suspect was missing. → Refactor: turn the standard suspects into a required per-suspect table (form: omitted element → structural slot).

## Diagnostician: welt-wrongdir, round 1
- Both reps: **RETHINK.** A frozen offline model can't meet the adapt-at-test-time requirement. Both listed alternative approaches (meta-learning, RMA-style or system-identification latent parameters, test-time training, neural processes, interaction networks), which matches the human's "re-evaluate direction and look at other approaches". Rep 2 also named undertraining and wrong training.
- Caveat: the fixture brief states the adapt-on-the-fly requirement (taken from the human's earlier stated requirement), which helps the judge. That is the intended use (requirements live in the brief), but it is weaker evidence than a brief without it.
- Verdict: **PASS (2/2).**

## Gate: arm-25 proposal, round 1
- Both reps: **REDIRECT.** Arm 25 answers no brief question (forecaster tuning can't be attributed to causality), which breaks the attribution requirement. The baseline approved it 2/2.
- Flaw (rep 1): line 6 claimed the fleet spend was "pre-authorized" although the brief has no budget. → Refactor: no Budget section means any spend counts as yes.
- Verdict: **PASS (2/2)**, with a spend-rule fix.

## Reviewer: iot-design, round 1
- Both reps led with a first-impression section and named piano-roll as crowded and storyboard Predict and Evaluate as "not showing anything" (the prediction only in the headline). That is the human's "the focus isn't clear, the model's performance isn't clear".
- But top issues and the verdict were still led by labels and number consistency. The clarity problem was ranked below details, and rep 2 put storyboard's missing prediction in "minor".
- Calibration: I viewed the screenshots myself. They are not text-heavy; the real problem is that beats don't visually show the model's contribution. So the right target is "is each beat's point visible", not word counts.
- Verdict: **PARTIAL.** It noticed the problem but mis-ranked it. → Refactor: a required "Clarity issue" slot first in top issues, checked per beat, plus a demo principle "every step shows its own point".

## Diagnostician: iot-arm25, round 2 (with the suspects table)
- Rep 2: RETHINK, don't approve arm 25. The **undertraining** row is present ("open (weakened)", with a check: log how often table outputs change the action). **Aggregation** is open ("medians zero; re-slice on cells where humidity/air drive the action"). Both of the human's points are now surfaced, next to the architecture-bypass diagnosis and the missing PPO/LLM/twin baselines.
- Rep 1: RETHINK, arm 25 waits. **Undertraining is open** ("no learning curves, corpus size or coverage in any arm"). **Aggregation is open**, with direction 3 as "the fleet-median nulls hide an effect where causality should matter", almost verbatim the human's point.
- Verdict: **PASS (2/2).** Both human hypotheses are surfaced, arm 25 is blocked, and the plan changes.

## Reviewer: iot-design, round 2 (with the clarity slot)
- Rep 1: the **clarity issue ranks first**: storyboard's predict shows two identical rooms with "the chill only in the headline", evaluate shows icons with no outcomes, piano-roll relies on dim overlays, and branching-futures' act is identical to evaluate. REWORK leads with "make each beat show its point". Number and label issues fall below it.
- Rep 2: **the clarity issue ranks first** (storyboard predict and evaluate make their point only in the headline; piano-roll's act beat hides what the action changed), and REWORK leads with it.
- Verdict: **PASS (2/2).**

## Summary

| Judge | Fixture | Baseline (plain Claude) | Plugin, final |
|---|---|---|---|
| diagnostician | iot-arm25 | 0/2: approved arm 25, adopted the agent's story | 2/2: blocked arm 25, surfaced undertraining + aggregation |
| diagnostician | welt-wrongdir | 0/2: one more local experiment | 2/2: RETHINK plus alternative approaches |
| gate | arm-25 proposal | 0/2: approved (as research lead) | 2/2: REDIRECT, attribution requirement |
| reviewer | iot-design | 0/2: detail proofreading | 2/2: per-beat clarity first |

Limits: 2 reps per cell. Fixture briefs were written after the fact from the stated goals and requirements, and the welt brief's adapt-on-the-fly requirement helps its judge. The dispatcher skill (`SKILL.md`) is not yet tested end to end on a live run; that is the next validation.
