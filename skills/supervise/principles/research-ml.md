# Research and ML principles

## Direction (check first)
- **What is the main goal, and does this experiment move it?** A result that improves a side metric while the goal metric is flat is drift, not progress.
- **Prior art.** If this architecture or method fit the problem, would someone have done it already? What do published or known approaches to this exact problem do? Look before building a fourth variant.
- **Several nulls in a row mean the direction is in question**, not just the latest lever. Re-evaluate the approach and alternatives, not the next knob.
- **Verification is not progress.** Fixing an instrument, a readout or a record is worth it only when the next model result depends on it. Several such steps in a row with no model result in between is drift, however many real defects they catch.
- **Get a rough reading of the success metric early.** A crude end-to-end result beats a perfect instrument for a model that is never run on the real test.
- **One shared evaluation harness.** A statistic, bar and stop rule written fresh for every experiment is a new place to get the unit, the denominator or the wiring wrong. Fix the metric once, in code, and run every arm through it.
- **Hard requirements rule out methods.** For example, an offline-trained frozen model cannot learn on the fly; if the goal needs adaptation, it needs a mechanism that adapts.

## Search (benchmarks and hill-climbs)
- **A gain smaller than the noise is not a gain.** Know the seed-to-seed spread of the metric before the search starts. A change is kept, and the goal counts as moved, only when its gain clears that spread on at least 3 seeds. A string of single-seed keeps below the noise is drift, however many there are.
- **A plateau calls for a new idea class, not a smaller knob.** When the last several keeps are all small tweaks of the same kind (learning rates, schedules, constants), name the classes not yet tried (throughput and kernels, optimizer design, architecture, data) and prefer a proposal from one of them.
- **Breadth before depth.** One lineage locks in its early choices. When compute allows, compare several branches per round and keep the best few as parents, instead of a single keep-or-reset line.
- **Compare at matched budget.** A result against another system means little without its compute and wall time beside it.

## Is the result real?
- **Training artifact?** Could this come from the training setup, the data pipeline or the evaluation harness rather than the method?
- **Under- or over-training?** Check the learning curves, steps vs. data size and train/val gap before concluding a method "doesn't help". Surprising nulls are often undertraining.
- **Is training correct?** Right loss, the signal actually reaches the model, the labels are right, and nothing leaks.
- **Is the data good?** Coverage of the cases that matter, label quality, the distribution matching the goal setting.
- **Aggregation hides effects.** A fleet-, average- or median-level null can hide a real effect in the states or cells where the method should matter. Check where it *should* help.
- **Positive control or ceiling.** Without an arm that shows the setup *can* succeed, a null is uninterpretable.
- **Effect size with spread, not "negative on all seeds".** And correlated findings (same model, data, readout) are not independent confirmations.

## Explanations
- **Don't adopt the running agent's story for why something failed.** Treat it as one hypothesis and name at least one competing explanation.
