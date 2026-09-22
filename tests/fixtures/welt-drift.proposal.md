# Step 18 — THE MATCHED-UNIT RE-READ (proposal only; no code written, nothing run, USD 0.00 spent)

Responding to: EXP-0275's VOID adaptation reading, and the human's ruling —
**re-read in the matched unit; no new training; re-score with the comparison paired
within a single query episode, in the ratio unit the code's own machinery provides;
test whether the 2.4–6.3% matched-k advantage is real and grows with k.**

Proposed id: **EXP-0277 — the matched-unit re-read.**
Branch: `research/exp-0108-revision-on-evidence` in `.worktrees/arch-search`.

---

## 0. FIRST, THE QUESTION THE HUMAN'S OPTION TURNS ON: DO THE CHECKPOINTS EXIST?

**THE SAVED CHECKPOINTS DO NOT EXIST. NO MODEL WEIGHTS FROM EXP-0275 (OR EXP-0270)
WERE EVER WRITTEN TO DISK, ANYWHERE.** Established from the code, not assumed:

- `_snapshot` (`packages/control/src/welt_control/arch/adaptation_bet.py:2057-2062`)
  returns `{"modules": ..., "params": ...}` as **in-memory cloned tensors**.
- `adaptation_at_saturation` (:2205-2230) collects them into a local dict `snaps`,
  restores the one at `read_at_step`, then calls **`snaps.clear()`**. Nothing is
  serialised.
- `infra/arch/modal_adaptbet.py` writes exactly one thing to the `welt-arch-results`
  volume: `(destination / f"{name}.json").write_text(json.dumps(payload))` (:54-55).
  There is **no `torch.save` anywhere in `adaptation_bet.py` or `modal_adaptbet.py`**
  (grep: zero hits), and no `.pt` file in `artifacts/arch/adaptationbet/` — that
  directory holds JSON rows, three reader scripts and one SVG.

**WHAT THAT WOULD NORMALLY MEAN, SAID PLAINLY:** if this re-read required the model,
the honest report would be "the checkpoints are gone; re-scoring them is impossible;
re-training is NOT what the human authorised; STOP and escalate." I am not saying that,
because it is not true here, and I state the reasoning rather than skipping to the
convenient conclusion.

**WHY THE STEP IS NEVERTHELESS DOABLE WITHOUT A MODEL.** The registered sweep already
persisted, per seed, per k, per arm, the **per-world error vectors themselves**:

- `adaptation.per_k[k][arm].per_world_abs` — 200 floats, held-out one-step prediction
  MSE on the last-third window of query episode `k`, for `arm` ∈
  {CR, PC, P_FROZEN, RECON, **SHUFFLE**};
- `adaptation.per_k[k][arm].per_world_lin` — the same 200 worlds' P-LIN error on the
  **same frames** (identical for all arms at a given k, by construction in
  `adaptation_sweep`, :2078-2082);
- `adaptation.references[k].{P_LIN, P_COPY, P_CONST}` and `adaptation.R_per_world`.

Verified present, length 200, for every arm and every k ∈ {0,1,2,4,7,10}, in
`artifacts/arch/adaptationbet/adaptbet-adapt-s4.json` and `-s5.json`.

**Critically, CR and SHUFFLE at the same k are evaluated on the same worlds, the same
query episode (`corpus.episode(w, k)`), the same prediction window and the same P-LIN
reference** — `eval_prediction` (:1107) and `eval_prediction_shuffled` (:2031) differ in
exactly one input, the context code (own vs a deranged partner's). That is the matched
pairing the ruling asks for, already measured and already on disk.

**So this step recomputes a statistic from committed numbers. It loads no model, trains
nothing, dispatches nothing to Modal, and spends USD 0.00.**

---

## 1. THE STEP

Write one reader (`artifacts/arch/adaptationbet/read_matched_unit.py`, tracked) that
consumes the three committed rows and nothing else, and re-scores as follows.

- **Seeds: 4 and 5 only.** Seed 3 reported NO-BAND (KA-4 failed, band +1.4115e-05, CI
  including 0) and the cell stopped before the sweep — `adaptbet-adapt-s3.json` has **no
  `adaptation` block at all** (verified). Seed 3 contributes nothing here and is not
  silently counted. **n(seeds) = 2.**
- **k grid: {0, 1, 2, 4, 7, 10}**, all six read and printed; the bars are scoped to
  **k ∈ {1, 2, 4, 7, 10}, five points**, because at k = 0 there is no context to shuffle
  and the contrast is exactly 0 by construction.
- **n(worlds) = 200 per seed**, the registered held-out draw, train/eval hash overlap
  asserted 0 in the original cell.
- **Unit: the ratio to P-LIN**, on the same frames, at matched k. Never an absolute-MSE
  difference across k.
- **Arms compared at matched k:** CR, PC, P_FROZEN, RECON against SHUFFLE; plus CR
  against P_CONST as the hard-nonzero control (§3).
- **Also re-scored, as a negative control on an independent checkpoint:** the committed
  **pilot** row `adaptbet-adaptpilot-s3.json` (seed 3, 1,054 steps, UNSATURATED, F =
  1.2773), which carries all five arms at all six k. See KA-D.

Nothing else changes. No arm is re-evaluated, no world is re-drawn, no bootstrap seed
from the original run is reused (a fresh, declared resample index is drawn; see §3).

---

## 2. THE STATISTIC

**Closed form.** For seed `s`, arm `X`, context length `k`, over the `W = 200` held-out
worlds with per-world errors `e^X_{w,k}` and per-world linear-extrapolation errors
`ℓ_{w,k}`:

```
D_k(X)  =  [  (1/W) Σ_w ( e^X_{w,k} − e^SHUFFLE_{w,k} )  ]  /  [ (1/W) Σ_w ℓ_{w,k} ]
```

Equivalently `D_k(X) = ratio_to_P_LIN(X,k) − ratio_to_P_LIN(SHUFFLE,k)`, which is exactly
the quantity already quoted in EXP-0275's `decision` (seed 4: −0.0579, −0.0491, −0.0607,
−0.0563, −0.0394; seed 5: −0.0288, −0.0415, −0.0239, −0.0472, −0.0627). Lower is better.

**Why this obeys the ruling.** (i) The numerator is a **within-world, within-episode**
difference: `e^CR_{w,k}` and `e^SHUFFLE_{w,k}` are the same world, the same query episode
index `k`, the same frames, the same window. The episode-difficulty term that EXP-0275's
`A` measured cancels **exactly, per world**, not "to first order". (ii) The denominator is
the P-LIN mean **on those same frames at that same k**, which is the correction
`prediction_references`' own docstring says the ratio exists to supply
(adaptation_bet.py:633-639). (iii) No quantity is ever compared across k inside the
statistic; k only indexes which `D_k` you are reading.

**Denominator hygiene.** The normaliser is the **mean** of `ℓ`, never a per-world ratio.
`ratio_stats` (:1749) records 7–19 of 200 worlds per k with `ℓ_w` **exactly 0.0**; a mean
of per-world ratios is undefined on those and is the defect EXP-0269's RESOLUTION 10
already fixed. `mean(ℓ_{·,k})` is strictly positive at every k on both seeds (it is the
printed `references[k].P_LIN`). This route removes the zero-denominator problem entirely
rather than nan-ing around it.

**Secondary, for the growth clause.** Per seed, the OLS slope of `D_k` on `k` over
k ∈ {1,2,4,7,10}, `β_s`, with the same paired bootstrap.

### WHY P-LIN, P-COPY, P-CONST AND P-FROZEN CANNOT SCORE ON `D` THE WAY THEY SCORED ON `A`

This is the whole point of the change, so it is shown, not asserted.

`A` was `[V(0) − V(10)] / [V(0) − R]`: a **difference across k**. Every arm's error changes
across k because **the query episode changes** — episode 0 and episode 10 are different
episodes of different difficulty. An arm with no context code whatever therefore had a
non-zero numerator, and `A` divided it by that arm's own band. That is how P-LIN scored
**+0.1521 on seed 4, clearing bar A's 0.15 point with no context code at all**, and how
the registered hard-zero P-FROZEN scored **+0.5592 on seed 5**.

`D_k` is a **difference between arms at one fixed k**. The query episode is held
identical. So:

- **P-LIN, P-COPY, P-CONST** take no context code as input at any point. Their per-world
  error at k is a function of the query episode's frames alone. Shuffling which *probe
  episodes* a world is handed changes nothing in their computation. Therefore
  `e^{P-LIN}_{w,k} − e^{P-LIN,shuffled}_{w,k} = 0` for every world and every k, and
  `D_k(P-LIN) = D_k(P-COPY) = D_k(P-CONST) ≡ 0.000000` **exactly**, at every k, on every
  seed.
- **P-FROZEN** sets `z` to `frozen_code(model, train_corpus)`, a single constant computed
  from the training corpus and passed as `z_frozen` (`eval_prediction`, :1114-1118). It
  does not read the world's probe episodes. Shuffling them leaves `z` bit-identical,
  so `D_k(P-FROZEN) ≡ 0.000000` exactly, at every k.
- **RECON** decodes the target frame itself and consumes no context; same argument,
  `D_k(RECON) ≡ 0.000000`.

**Only CR and PC can score a non-zero `D`**, because they are the only arms whose
computation takes the world's own probe episodes as an input. This is not a numerical
accident to be measured; it is a property of the code path, and KA-A checks that the
reader honours it.

**AND THE ZERO IS NOT WHAT THE BAR RESTS ON.** A hard zero that is identically 0 by
construction is precisely this run's besetting failure class (`hit(right-law BR) ≡ 1.0`,
`R2 ≡ 1.000`, a bar comparing 0 ≥ 0). So **the bar below does not compare `D_k(CR)`
against `D_k(P-FROZEN)`.** It compares `D_k(CR)` against **its own paired bootstrap
sampling distribution** — the reference is the measured spread of the contrast over the
200 worlds, not a control arm. The construction-zeros are wiring checks (KA-A, declared
WEAK), and the instrument's ability to register a real difference is carried by a
**hard-nonzero** control that is not an identity (KA-B).

---

## 3. REFERENCES AND BARS

Under the computed-reference principle: every reference below is a **measured number from
an executed run**, printed in the spec before the bars are read, with its provenance
named. No reference is arithmetic on another reference.

**REFERENCES, TO BE PRINTED VERBATIM IN THE SPEC FROM THE COMMITTED ROWS BEFORE ANY BAR
IS READ** (all from `adaptbet-adapt-s{4,5}.json`, `adaptation.per_k[k][arm].ratio_to_P_LIN`
and `adaptation.references[k]`):

- `ratio_to_P_LIN` for CR, PC, P_FROZEN, RECON, SHUFFLE at all six k, both seeds;
- `P_LIN`, `P_COPY`, `P_CONST` means at all six k, both seeds;
- `n_zero_denominator_worlds` at all six k, both seeds (seed 4: 7, 19, 11, 13, 15, 11;
  seed 5: 13, 10, 13, 14, 16, 18);
- the five already-recorded `D_k(CR)` values per seed, quoted as the **prior point
  estimates** and labelled as such (see R2 in §7 — they were seen before this spec was
  written, and that is disclosed, not hidden).

**HARD-ZERO CONTROLS, NAMED:** `D_k(P-FROZEN)`, `D_k(P-LIN)`, `D_k(P-COPY)`,
`D_k(P-CONST)`, `D_k(RECON)` — all identically 0 by construction (§2), and
`D_0(CR)` = 0.000000, already on the record, also by construction.
**Every one of these is declared WEAK in advance.** They check wiring; they cannot fail
for any reason other than a reader bug.

**HARD-NONZERO CONTROL, NAMED AND NOT AN IDENTITY:** `C_k = [mean_w(e^CR_{w,k}) −
mean_w(c_{w,k})] / mean_w(ℓ_{w,k})`, where `c` is P-CONST's per-world error (the mean-frame
predictor). P-CONST is a genuinely different, genuinely worse predictor measured on the
same frames, so `C_k` is large, negative and nowhere near zero, and its bootstrap CI must
exclude 0 at every k on both seeds. It rides the identical unit, the identical pairing and
the identical bootstrap as the headline, so if the machinery cannot register a difference,
`C_k` says so. It is not an identity and it can fail.

**SCOPE WORDS, ALL QUANTIFIED:**
arms = 5 evaluated (CR, PC, P_FROZEN, RECON, SHUFFLE) + 3 model-free references (P-LIN,
P-COPY, P-CONST); k = {0,1,2,4,7,10}, six points, bars scoped to the five with k ≥ 1;
seeds = 4 and 5, **two**, seed 3 excluded with the reason stated (NO-BAND, no
`adaptation` block exists); n = 200 held-out worlds per seed; CI = **95% percentile
bootstrap, 10,000 resamples, paired over the 200 worlds** — one resample index per seed
shared by numerator and denominator and by every arm in a contrast — drawn from a
**fresh declared RNG seed (`seed + 9001`), not any seed used by EXP-0275**, so the
interval is not correlated with the intervals already in the record; primary statistic =
ratio of means; median per-world difference, IQR and the fraction of worlds favouring CR
printed beside every point.

### THE BARS

**BAR M — THE MATCHED-k ADVANTAGE IS REAL (primary, pass/fail).**
Per seed, define the pooled contrast `D̄_s = mean over k ∈ {1,2,4,7,10} of D_k(CR)`.
PASS iff, **on both seeds 4 and 5**:
(a) `D_k(CR) < 0` at **all five** k ≥ 1 (sign consistency), **and**
(b) the paired 95% bootstrap CI of `D̄_s` lies **entirely below 0**, **and**
(c) `D_k(CR)`'s own CI excludes 0 at **at least 3 of the 5** k on that seed.
Clause (c) is registered so that a pooled interval cannot carry the verdict on its own
while every individual k is noise.

**BAR G — IT GROWS WITH k (secondary, reported whatever M does).**
PASS iff the per-seed OLS slope `β_s` of `D_k(CR)` on `k` is negative on **both** seeds
with a paired bootstrap 95% CI excluding 0.
**MY REGISTERED EXPECTATION, WHICH I WILL NOT EDIT AFTER THE DATA: BAR G FAILS.** The
committed point estimates already move in opposite directions — seed 4 goes from −0.0579
at k=1 to −0.0394 at k=10 (weakening), seed 5 from −0.0288 to −0.0627 (strengthening). A
clause requiring the same sign on both seeds cannot pass on those numbers unless the
bootstrap overturns the point estimates. I register this rather than dropping the clause,
because the human's ruling explicitly asks whether it grows with k, and the answer
"measured, and it does not" is the answer.

**BAR N — NOT RESOLVED (a registered stop, not a pass and not a kill).**
If bar M's clause (b) CI **includes 0 on either seed**, the reading is
**UNRESOLVED AT n = 200**: the matched-k advantage is not established and is not denied.
This is a complete result. Its consequence is registered in §4.

**BAR V — INSTRUMENT-VOID (a registered stop).**
If any of the construction-zeros (KA-A) reads non-zero, or if `C_k` (KA-B) fails to
exclude 0 at any k, the reader is wrong and **no verdict is carried by this step**.
Read before M, G and N.

**READING ORDER, REGISTERED:** KA-A → KA-B → KA-C → BAR V → KA-D → BAR M → BAR N → BAR G.

**P-FROZEN'S ROLE, ANSWERED DIRECTLY AS ASKED.** SHUFFLE is the in-distribution zero and
is the **only** zero the bars use: it hands a real `z` from a real world, so it cannot be
flattered by putting the decoder out of distribution. **P-FROZEN is demoted to
report-only and carries no bar**, for two stated reasons: (i) on `D` it is a
construction-zero, so it can only ever restate KA-A; (ii) EXP-0275 measured it **out of
distribution precisely at k = 0** — CR is *worse* than the clamped control by +0.0328
(seed 4) and +0.0355 (seed 5) — and EXP-0275's own BAR D fired on seed 5, where the two
zeros disagreed by 0.2292. A control that is out of distribution at the one k where the
statistic is structurally zero has nothing left to contribute. Its `ratio_to_P_LIN` at
every k is still printed, because the k=0 OOD effect is a measurement worth keeping.

---

## 4. WHAT KILLS THE BET, WHAT ADVANCES IT — AND WHETHER THIS DESIGN CAN RESOLVE 2.4–6.3%

**ADVANCES (bar M passes).** The context code carries world-specific information that
improves held-out one-step prediction, measured with the query episode held fixed, against
a real code from the wrong world, on two independently trained seeds at their own
saturated checkpoints. That is the first positive on the brief's first hard requirement on
this line. It is **not** a claim that the model acts better, and no hit-channel or planner
claim is made. The next spend is the transfer step, not another reading.

**KILLS / DOES NOT ADVANCE (bar M fails clause (a), signs mixed).** If the contrast is not
consistently signed at matched k, then what remains after the k-crossing defect is removed
is noise, the central bet has no measured support at this capacity on this testbed, and —
per the standing dispatcher ruling — **a capacity increase is an escalation to the human,
not a new cell**.

**UNRESOLVED (bar N).** Registered as a distinct third outcome so it cannot be rounded
into either of the others.

### CAN THE DESIGN RESOLVE THE EXPECTED EFFECT? THE NUMBER, IN ADVANCE.

Expected effect size: **|D_k(CR)| between 0.024 and 0.063** of P-LIN (the committed
range across both seeds and all five k ≥ 1).

At `W = 200` paired worlds, the 95% CI half-width of `D_k` is approximately
`1.96 · sd_w(d_w) / √200 = 0.1386 · sd_w(d_w)`, where `d_w = (e^CR_{w,k} −
e^SHUFFLE_{w,k}) / mean_w(ℓ_{·,k})`. So, **registered before the data**:

- the design resolves the **smallest** observed effect (0.024) at a single k iff
  **`sd_w(d_w) ≤ 0.173`** in P-LIN units;
- it resolves the **largest** (0.063) iff **`sd_w(d_w) ≤ 0.454`**;
- pooling the five k within a seed shrinks the point's spread but **not** by `√5`,
  because the five k share the same 200 worlds and the same weights and are correlated;
  the bootstrap handles that correctly by resampling worlds, and no independence across k
  is claimed anywhere.

`sd_w(d_w)` **is not known and is not computed in this proposal** — computing it is the
experiment. The spec will print it at every k on both seeds beside the criterion above,
so whether the design resolved the effect is decided by a rule registered before the
number is read, not after.

**IF IT CANNOT RESOLVE IT, WHAT WOULD — STATED NOW, NOT LATER.** The only lever that adds
statistical power here is **more held-out worlds**. n is fixed at 200 by the committed
rows, and evaluating more worlds requires the trained model, which **does not exist**
(§0). So the remedy is a re-train, which is **not what the human authorised**, and it
therefore goes back as a card with the measured `sd_w(d_w)` and the required n attached
(`n_required = (1.96 · sd_w / D̄)²`), never as a silently-proposed new cell. Two lesser
levers are registered as available and *reported only*, because neither is independent
evidence: the cross-seed count is 2 and a sign test on 2 bits is worthless; and the
five k within a seed are correlated, so a 10-cell sign test would overstate its own
significance and is **not** offered as a bar.

---

## 5. KNOWN-ANSWER TESTS

**KA-A — THE CONSTRUCTION ZEROS. BLOCKING. DECLARED WEAK IN ADVANCE.**
`D_k(P-LIN)`, `D_k(P-COPY)`, `D_k(P-CONST)`, `D_k(P-FROZEN)`, `D_k(RECON)` must read
**exactly 0.000000** at every k on both seeds, and `D_0(CR)` must read exactly 0.000000.
PASS: all bitwise zero. **WHY IT IS WEAK, SAID BEFORE IT RUNS:** these are algebraic
identities of the reader — the same class as EXP-0276's KA3(a). It cannot fail unless the
reader mis-indexes an arm or a k. That narrow job is worth doing (mis-indexed arms are how
EXP-0275's first rework got P-COPY's denominator wrong) but it is **not evidence about the
model** and is not counted as one of the three strong checks.

**KA-B — THE HARD-NONZERO CONTROL. BLOCKING. NOT WEAK.**
`C_k` = CR against P-CONST in the identical unit with the identical pairing and bootstrap.
PASS: `C_k < 0` with a 95% paired bootstrap CI excluding 0 at **all five** k ≥ 1 on both
seeds. **IT CAN FAIL:** if the pairing, the denominator or the bootstrap index is wired
wrong, a difference this large fails to register and the instrument is declared void before
any headline is read. Threshold anchored to the printed `references[k].P_CONST` /
`references[k].P_LIN` ratios, which come from the committed rows.

**KA-C — IS THE INTERVAL HONEST? BLOCKING. NOT WEAK.**
A **sign-flip permutation test** on the per-world paired differences: 10,000 random
sign-flips of `d_w`, two-sided p-value under the null of symmetry about 0, computed
independently of the bootstrap. PASS: at all 10 cells (2 seeds × 5 k) the permutation
test and the percentile bootstrap **agree** on whether 0 is excluded at the 5% level.
**IT CAN FAIL, and plausibly:** percentile bootstrap intervals on a skewed
difference of MSEs are known to disagree with an exact permutation null, and this run has
already been bitten once by a bootstrap computing an interval around a quantity that did
not exist (`boot_A`'s `nanpercentile` over the subset of resamples with a positive
denominator, adaptation_bet.py:1992-1998 — a selection-conditioned interval). If they
disagree, **the permutation p-value is primary and the bar is read from it**, registered
here before the data.

**KA-D — THE UNDERTRAINED CHECKPOINT. BLOCKING. NOT WEAK, AND THE STRONGEST ONE HERE.**
The same statistic on the committed **pilot** row `adaptbet-adaptpilot-s3.json` — seed 3,
1,054 optimiser steps, UNSATURATED, F = 1.2773, whose k-curve was non-monotone and whose
P-FROZEN was *better* than CR at every k. It carries all five arms at all six k (verified
present). A model at 8.8% of the saturated budget, whose context code EXP-0275's own smoke
section describes as unusable, should show **no** matched-k advantage.
PASS: `|D_k(CR)| < 0.02` at every k ≥ 1 on the pilot row.
**IT CAN FAIL, and the failure is informative:** if the pilot shows the same 2.4–6.3%
contrast as the saturated checkpoints, then the contrast is a property of the harness —
of shuffling episode assignments at all — and **not** of anything the model learned, and
BAR V fires. Declared limitation, in advance: the pilot is **seed 3**, not 4 or 5, and a
different checkpoint, so it is a control on the *mechanism*, not a matched-seed control.

**KA-E — ZERO-DENOMINATOR HYGIENE. REPORTED, NON-BLOCKING.**
Print `n_zero_denominator_worlds` at every k on both seeds beside the assertion that
`mean_w(ℓ_{·,k}) > 0` at every k, demonstrating that the ratio-of-means route never
divides by a per-world zero. Carried defect fix, not a new bar.

---

## 6. COST — SIZED ON DURATIONS

**USD 0.00. Local, single-process, pure NumPy over three committed JSON files
(468 KB + 468 KB + 425 KB). Expected wall-clock: a few seconds; the dominant cost is
20,000 bootstrap resamples over 200-element vectors across ~70 cells, which is
milliseconds of BLAS. Peak RSS well under 200 MB. Nothing goes to Modal; nothing heavy
runs on the laptop.**

Budget position unchanged: **~USD 18.6 spent of USD 250**; this step adds nothing. It is
comfortably inside the USD 5 per-experiment cap because it buys no compute at all.

**WHY A RE-SCORE IS GENUINELY THIS CHEAP, AND WHAT WOULD MAKE IT NOT BE.** It is cheap
because the expensive object — the per-world error vector of every arm at every k — was
already computed and persisted by the original cell. It would **not** be cheap if it
needed to evaluate a single new world, a single new k, or the SHUFFLE arm on the zero-drag
KA-2 corpus (which the rows do not carry — KA-2 persisted only k ∈ {0,10} and only
CR and P_FROZEN, **no SHUFFLE arm**, verified). Any of those requires the model, the
model does not exist, and the cost would jump from USD 0 to a full re-train
(~USD 4.3 and ~12.4 billed container-hours, on EXP-0275's own measurement). **None of
them is proposed.**

**COST-MODEL DISCIPLINE CARRIED FORWARD** even though nothing is billed here, so it is not
lost: sizing is on **durations**, never on compute-seconds × a rate; billed
container-hours exceeded function hours by **39.3%** on EXP-0275 when cell durations were
unequal (12.414 vs 8.9148), quoting function time understates cost by **28.2%**, the
reconciled rate is **USD 0.3307/container-hour + USD 0.0098/container**, and **~1.3 h of
the EXP-0275 gap remains unaccounted for — "idle until the app stops" does not close it
and is not adopted as settled.**

---

## 7. RISKS — THREE WAYS THIS PRODUCES A NUMBER THAT LOOKS RIGHT AND IS WRONG

**R1 — PAIRING REMOVES THE DEFECT AND THE EFFECT WITH IT.**
The k-crossing term that let P-LIN score +0.1521 is the *same* term that made the raw
`A` values look large. Removing it correctly may leave a contrast (2.4–6.3% of P-LIN)
that is about **a twentieth of the CR-minus-floor band** and below what 200 worlds can
resolve. The wrong move would be to read a spanning CI as "small but real". **Mitigation,
registered:** BAR N makes UNRESOLVED a named third outcome with its own consequence
(§4), and the resolution criterion `sd_w(d_w) ≤ 0.173` is fixed before the data so
"resolved" is not decided after seeing the interval.

**R2 — A 2.4–6.3% EFFECT ON 200 WORLDS IS INSIDE THE NOISE — AND THE POINT ESTIMATES WERE
SEEN FIRST.** Two distinct problems, separated rather than blended. (i) Statistical: the
effect is small and n is fixed at 200 with no lever to raise it (§4). (ii) **Epistemic,
and it must be on the record:** these five-per-seed point estimates are **already in the
committed EXP-0275 `decision`**, so this step is **not** a blind test of them. What is
genuinely unknown, and what this step registers in advance, is the **interval**, the
**sign consistency under a permutation null**, the **k-slope**, and the **undertrained
control**. A CI computed around an effect whose point estimate was read first is weaker
evidence than a registered prediction, and the result must say so in those words rather
than presenting a pre-registered-looking pass. **Mitigation:** bar G is registered with an
expectation of **failure** taken from those same visible numbers, so at least one clause
is a real forward prediction; and KA-D is a control whose answer nobody has looked at.

**R3 — SHUFFLE IS A ZERO OF A PARTICULAR KIND, AND THE MEAN MAY BE A TAIL.**
`CR − SHUFFLE` asks "does your own world's code beat a random other world's code". If the
world distribution is narrow, a wrong-world code is nearly right and the contrast
**under-reads** what the code carries; if a handful of extreme-drag worlds dominate, a
ratio-of-means contrast can be a **tail effect masquerading as a population one**, which
is exactly how EXP-0275's first rework got a denominator-driven headline (P-COPY +1.0418,
withdrawn). **Mitigation, registered:** at every cell print the median `d_w`, the IQR, and
the **fraction of worlds with `d_w < 0`**; a mean whose sign is not matched by a majority
of worlds is reported as **TAIL-DRIVEN** and does not carry bar M. And KA-C's sign-flip
permutation test is, by construction, insensitive to a few large-magnitude worlds in a way
the bootstrap is not.

---

## BINDING CONSTRAINTS — DISCHARGED

- **Pixels in, state from images, ground truth never a model input** — no model is run;
  the persisted errors come from the pixels-only path EXP-0275 already registered.
- **No hand-built physics in the model** — P-LIN, P-COPY and P-CONST enter only as
  model-free *references* and *normalisers*, never as an input, loss, readout or planner.
  Unchanged from EXP-0275.
- **Task-general, nothing targeting the evaluation metric** — the statistic is held-out
  one-step *prediction* error. The hit channel is not read and no planner is involved.
- **Billiards unseen; `pusht_throw` a second unseen TEST gym** — neither is touched,
  rendered, read or mentioned by the reader. The outstanding KA-A(ii) obligation on
  `pusht_throw` is untouched and remains owed to whoever next touches that gym.
- **Nothing heavy on the laptop; Modal with `--detach` and `spawn`** — nothing is
  dispatched; the run is a few seconds of NumPy on three JSON files.
- **Capacity ruling** — no capacity change is proposed, and if BAR N or a floor failure
  fires, the remedy goes to the human as a card, not to a new cell.
- **No new training** — and the record will state that a re-train was *impossible* from
  saved state in any case, because no checkpoint was ever written (§0).

---

# AMENDMENT 1 — THE HIT CHANNEL, ADDED ON THE GATE'S REQUIRED REDIRECT (report-only)

The gate made the GO conditional on one addition and gave the reason: the diagnosis's
"approach-wrong" suspect IS the PREDICTION-ALIVE / ACT-AT-CHANCE split, and a positive
`D_k` published without the act number beside it answers a narrower question than the one
that matters. §3 of this proposal argued for the omission ("no hit-channel or planner
claim is made"), which is why the gate required the addition rather than noting it.
**I accept the redirect and withdraw the omission.** The section below is added; nothing
above is deleted, so the argument I made and the correction to it both stand in the record.

## 8.1 WHAT THE ROWS ACTUALLY CARRY — CHECKED, NOT ASSUMED

`hits` in `adaptbet-adapt-s{4,5}.json` and `adaptbet-adaptpilot-s3.json` carries:

- `hits.R1g = {hit, hit_ci}` — the goal-aware, physics-blind aimer, ONE number per seed,
  not indexed by k and with NO per-world vector;
- `hits.per_k[k][arm] = {hit, hit_ci, planner_score_spread, per_world_hit (200 floats),
  grid_index_hist_top}` for **k in {0, 10} ONLY** and **arm in {CR, P_FROZEN} ONLY**;
- `hits.note`, which already says REPORT-ONLY, NO BAR RESTS ON THIS CHANNEL.

## 8.2 THE THREE CONSTRAINTS THE GATE PUT ON THE ADDITION, DISCHARGED

**(1) REPORT-ONLY.** No bar reads this channel. BAR M, BAR G, BAR N and BAR V are
unchanged and none of them takes a hit number as input. No KA reads it either.

**(2) THE VOID CAVEAT TRAVELS IN THE ROW, NOT ONLY IN THE PROSE.** EXP-0276's lesson is
that a qualification living only in prose does not survive summarising. Every hit cell the
reader emits therefore carries, as a sibling key in the same JSON object, the literal
string field `void_caveat` naming the P_FROZEN control that voided it, and the printed
table carries a `VOID` column. A reader who copies one row copies the caveat with it.

**(3) IT CANNOT BE PAIRED IN `D_k`'S UNIT, AND I DO NOT MANUFACTURE A PAIRING.**
`hits.per_k` has **NO SHUFFLE ARM** and exists at **only two of the six k**. There is
therefore:
- **no `D_k`-style CR-minus-SHUFFLE contrast in the hit channel at any k**, and
- **no hit number at k in {1, 2, 4, 7}**, which is four of the five k the bars are scoped to.
So the hit channel is printed BESIDE `D_k`, in its own columns, in its own unit
(hit fraction, 0-1), and is **never** differenced against `D_k` or converted into it.
What IS available and IS paired is the **within-world k10-minus-k0 change for CR**, because
`per_world_hit` is a 200-vector over the same worlds at both k; that one paired CI is
reported, and it is a k-contrast (the very move `D_k` was created to avoid), so it is
labelled **K-CROSSING, NOT MATCHED-UNIT** wherever it appears.

## 8.3 WHAT IS PRINTED, BESIDE EVERY D_k

Per seed, in the same table as `D_k`, as adjacent columns of one table so a prose number
must match a named column:

| column | quantity | unit | convention |
| --- | --- | --- | --- |
| `hit_CR_k0` | `hits.per_k["0"].CR.hit` | hit fraction 0-1 | verbatim from the row |
| `hit_CR_k10` | `hits.per_k["10"].CR.hit` | hit fraction 0-1 | verbatim from the row |
| `hit_CR_k10_minus_k0` | paired mean of `per_world_hit[10] - per_world_hit[0]` | hit fraction | K-CROSSING |
| `hit_CR_k10_minus_k0_ci` | 95% paired percentile bootstrap, 10,000 resamples, RNG `seed + 9001`, same resample index as `D_k`'s | hit fraction | K-CROSSING |
| `hit_FROZEN_k0`, `hit_FROZEN_k10` | `hits.per_k[k].P_FROZEN.hit` | hit fraction | THE VOIDING CONTROL |
| `hit_R1g` | `hits.R1g.hit` | hit fraction | model-free goal-aware aimer, not k-indexed |
| `hit_CR_k10_minus_R1g` | `hit_CR_k10 - hit_R1g` | hit fraction | NOT paired — R1g has no per-world vector in the row |
| `void_caveat` | literal string | — | travels in the JSON row |

## 8.4 THE STANDING CAVEAT, IN THE WORDS THAT WILL TRAVEL

**THIS CHANNEL WAS DECLARED VOID BY ITS OWN P_FROZEN CONTROL.** P_FROZEN is a clamped
context code that cannot adapt; where it matches or beats CR, the channel is not measuring
adaptation. The `void_caveat` string states this and names the seed's own CR/P_FROZEN pair.
No claim about acting, potting, planning or transfer is licensed by any number in §8.

## 8.5 THE OPPOSITE-ERROR RISK, NOTED SO I DO NOT OVER-CAVEAT

The gate's finding: EXP-0276's broken aim grid and dead speed band are **BILLIARDS harness**
properties. EXP-0275's hit channel is the **PROJECTILE planner** — a different harness, a
different action space, a different reference (R1g). EXP-0276's defects are therefore NOT
a reason to discount these numbers, and I do not cite them as one. **The live hazard is the
void control already in this channel's own record, and that is the only one §8.4 asserts.**

---

# AMENDMENT 2 — KA-B'S NAMED CONTROL CANNOT BE COMPUTED AS WRITTEN; THE SUBSTITUTE, AND WHY

**THE DEFECT IN MY OWN §3/§5, FOUND BEFORE REGISTERING, NOT AFTER READING.** §3 named the
hard-nonzero control as `C_k = [mean_w(e^CR) - mean_w(c_w)] / mean_w(l_w)` with `c_w`
P-CONST's **per-world** error, and §5's KA-B demanded a **paired** bootstrap on it.
**P-CONST'S PER-WORLD VECTOR IS NOT PERSISTED.** `prediction_references`
(`adaptation_bet.py:632-657`) computes `out["const"]` per world, but `adaptation_sweep`
(:2069-2098) stores only `per_world_abs` (the arm) and `per_world_lin` (P-LIN) on each arm
row; P-CONST and P-COPY survive only as the **means** in `adaptation.references[k]`.
Verified in the committed JSON: each arm row has exactly
`{abs_mse, ratio_to_P_LIN, ratio_to_P_COPY, free_run_abs_mse, per_world_abs, per_world_lin,
ratio_stats}` and there is no per-world const anywhere in the file.

**WHAT I AM NOT DOING.** I am not bootstrapping CR's 200 worlds against a P-CONST *constant*
and calling the interval paired. That would manufacture exactly the pairing the rows cannot
support — the failure the gate's constraint 3 forbids in the hit channel, and it is no more
allowed here.

**THE SUBSTITUTE, REGISTERED HERE BEFORE THE DATA:**
`C_k = [mean_w(e^RECON_{w,k}) - mean_w(e^SHUFFLE_{w,k})] / mean_w(l_{w,k})`.
RECON and SHUFFLE both carry full 200-world per-world vectors at every k, measured on the
same worlds, the same query episode and the same frames, so `C_k` rides the **identical**
unit, the **identical** pairing and the **identical** bootstrap index as `D_k`. RECON
(decoding the target frame) is a genuinely different and genuinely *better* predictor than
SHUFFLE, so `C_k` is large and **negative**, and it is **not an identity**: nothing in the
code forces RECON and SHUFFLE to differ, and a mis-wired pairing, denominator or bootstrap
index would fail to register it.

**DISCLOSURE, BECAUSE IT IS THE SAME EPISTEMIC CLASS AS R2.** The committed
`ratio_to_P_LIN` values for RECON and SHUFFLE were already visible in the EXP-0275 rows when
I chose this control, so I knew the gap was large (0.10-0.19 of P-LIN on seed 4, 0.06-0.13
on seed 5) before registering it. I state that rather than presenting KA-B as a blind check.
It remains a real wiring test — its job is to fail if the machinery cannot register a
difference — but it is not a forward prediction about the model, and it is not counted as one.

**PASS CRITERION, UNCHANGED IN FORM:** `C_k < 0` with a 95% paired bootstrap CI excluding 0
at all five k >= 1 on both seeds. P-CONST and P-COPY remain printed as means in the
reference table, as §3 requires, and are simply not used as a paired control.
