Two verification tasks are out: arm 22's agent is re-checking its Linux ledger for the fork corruption signature against single-process re-simulations, and arm 24's agent will confirm whether its running grid uses spawn and sweep the ledger before writing a verdict. The campaign summary is saved to memory.

Everything else waits on results or on you: arm 24's fleet, the two verification reports, your click-through of the UI worktree and the deploy call, and whether to go ahead with arm 25 once the harness fixes are in.

---

Arm 24's fleet landed: **null, with one tail cell significantly worse, so no scoreboard row.** Wellbeing within 0.06 of arm 18 on every weather, two weathers bit-identical, medians zero everywhere. The one failing cell is the priced heatwave return, mean −0.26 on 4 wins out of 200. That matches what the pilot predicted: with the physics forecast in place, a better cross-room thermal law has no channel to the decision.

On the fork question: the box ran under fork, but the corruption signature is absent from this ledger, all 2,400 cells are full length with zero retries, and 360 cells agree bit-for-bit between a macOS spawn run and the Linux fork run. The agent is still re-running the full grid under spawn on a second box and diffing cell by cell before it writes the verdict into the scoreboard, and it will correct its earlier attribution of the aborts to the occupant event if the sweep says so.

That closes the three table arms: 22 worse, 23 a better predictor with no control gain, 24 null. Arm 18 stays. The forecaster is the next lever, pending your go on arm 25 and the harness fixes.

---

Arm 22's ledger is clean. Every one of its 4,600 cells is full length, the priced-return identity that can only hold when the energy log matches the tick count holds everywhere, and 200 cells re-simulated with no process pool at all agree with the forked ledger to one ULP, including the noop block the defect would corrupt. Its verdict stands unchanged.

One useful side finding: the harness reproduces across arm64 and x86 to about 1e-14, so pilots and fleets can legitimately be gated across architectures. And one exposure worth noting for the fix queue: the write-time guard that would catch the fork corruption only fires when an energy-weighted reward column is in play, so an arm gated on comfort-only columns would not be protected.

Arm 24's spawn re-run is the last thing in flight. After that everything waits on you.

---

Everything is closed out. The campaign is done, all three AWS instances are confirmed terminated in both regions, nothing runs locally, and the work item is finished in team memory.

**Where things stand**

- **Table campaign**: three arms, three graveyard lines, arm 18 stays. Arm 22 was worse and showed the humidity class was never the fix. Arm 23 predicts temperature measurably better but gains nothing on control. Arm 24 is null, with the door-versus-wall result and the finding that a more coherent cross-room law forecasts worse at decision time. The shared cause is that arm 18's physics thermal forecast overwrites the temperature channel, so table improvements have no path to the decision. The lever left is the forecaster on air and humidity.
- **Arm 24's spawn re-run** matched the fork ledger on all 2,400 cells with zero float delta, so both Linux ledgers are trustworthy. The fork hazard, the unseeded occupant event, and the shared payload path are on the fix queue and must land before the next gate.
- **UI worktree**: 41 commits ahead of the last deploy, gate green, not pushed. Landing page with demos, guided tour, the six-slide "How it works", the pool fix and the re-staged shower are all in it.

**Your calls**

1. Click through http://127.0.0.1:5174 and say the word to push and deploy.
2. Whether to run arm 25, the disturbance-aware forecaster, once the harness fixes are in.
