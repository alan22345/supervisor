## Research work: the search loop
- **Measure the noise first.** Before searching, run the starting point on a few seeds and record the spread. Every later gain is read against it.
- **A step is a round.** When you can run experiments side by side, a step tries several variants (branches) from the best parents so far, runs them in parallel, and keeps the best few as the next parents. With one GPU, a step is one experiment.
- **Confirm before you keep.** A variant that beats its parent on one seed is a candidate. Re-run it on at least 3 seeds and keep it only if the mean gain clears the noise. Report the gain with its spread.
- **Keep an idea log.** One line per idea: what changed, its class (hyperparameter, schedule, optimizer, architecture, throughput/kernels, data), effect with spread, kept or not. Read it before proposing, and don't repeat a failed idea in new words.
- **When gains shrink, change class.** If the last few keeps were all small tweaks of one class, the next round tries a class the log has not covered.
- **Profile before you optimise speed.** For kernels and throughput work, read a profile (ncu, nsys or the torch profiler) and aim at where the time actually goes.
- **Search cheap, confirm on target.** Search may run on cheaper or more plentiful hardware. Every reported number is re-run on the target hardware.
