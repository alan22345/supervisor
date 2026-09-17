Verified — EXP-0243's rows write as `incontext-hidden-*`, so EXP-0242's data can't be overwritten. The build anticipated that.

**EXP-0243 is running.** Three seeds, app `ap-Y3emJJ3x6zrGesfjtfTvz8`. Sized from EXP-0242's *measured* 62–69 min, not the cost model I already know under-predicts this cell shape.

Three things got fixed before it went out, all of which would have compromised the result:

**A fabricated number.** The driver's docstring claimed "measured: 0.700 → 0.168." My independent run gave 0.860 → 0.499. Those figures were a placeholder the cut-off agent never replaced, sitting in the code labelled as measured. Corrected — and the leak check itself passes, which is what matters.

**A misdescribed experiment.** I'd registered this as "the model must predict an outcome it hasn't seen" and implied the baseline knows nothing. At zero rest, the pre-push window *is* the evidence window, so every arm sees push 1's response — only `evidence` is told the **force** that caused it. The build found this and pinned it as a test rather than letting it show up in a result.

That's a better experiment than the one I specified. The ground-truth rule needs exactly two terms: the response you observed, and the force that produced it. The first is visible to every arm; the second reaches only one. So it varies precisely the missing ingredient, holding perception constant.

**An overstated headroom claim.** I'd written that evidence could recover 0.499 → 0.860. But 0.860 came from seeing the answer — a different task. This experiment doesn't measure its own ceiling, so a positive result is interpretable in size, a null only in sign. Said so in the registration.

Results in roughly an hour. If evidence still doesn't help *here* — with the answer hidden, the camera fixed, and the model handed both terms of an exact rule — that's a real negative, and it points at the same relational gap as the within-scene ranking failure rather than at perception.

---

All three EXP-0243 cells landed. Let me pull and read them.

---

Complete. Writing it up.

---

**All three seeds in. Your objection was right, and now we have a clean result behind it.**

**The fix worked.** Hiding the answer knocked the baseline from ~0.82 down to ~0.47 — a big drop, but still well above guessing. So the task became a genuine prediction problem instead of a reading-off-the-answer problem. That's the check I insisted on, and it passed.

**And evidence still doesn't help.** Negative on all three seeds. The useless drift clip does marginally *better* than real evidence.

Here's why this null is worth something where the last one wasn't. Every version of the model **sees** how the ball responded to the first push. Only one version is additionally **told how hard that push was**. The true rule needs exactly those two things and nothing else — and it's essentially exact, accurate to a fraction of a percent. The camera is fixed. The room to improve is real.

It still can't do it. **It cannot combine two numbers it has both been handed.**

That's not a seeing problem. It's a relating problem — and it's the third independent time this has shown up:

- The model ranks how hard things get hit **across different scenes** well (0.54), but **between options in one scene** at chance (0.02)
- Training it to explicitly *compare* options was the only thing that ever moved that
- And now: handed both halves of a simple rule, it won't put them together

Two of those three only budged when we changed **what the loss demanded**, not what the model could see. That's a strong pattern: this architecture learns exactly what it's asked for and gets nothing adjacent for free.

**What I won't claim:** how *much* better it could have done. The 0.86 figure came from seeing the answer, so it isn't this task's ceiling, and I didn't build an arm that would measure the real one. Only the sign of this null is interpretable — I pre-registered that limit rather than discovering it conveniently afterwards.

Strike is still at chance, but with contact only reaching ~0.47 there isn't much capability to transfer, so that tells us little either way.

**Where this leaves your original point.** A frozen pre-trained network doesn't learn on the fly — confirmed, under conditions deliberately built to make it easy. The evidence now points at a state-carrying or explicitly relational primitive rather than more perception work, since perception is fixed and measured.

That's a natural stopping point, or the start of the next build. Your call.
