# Brief: transferable physics from pixels

## Goal
Find a model architecture that learns from several environments and keeps updating what it knows as it gathers more experience, so that it can act in an environment it has never trained on. Physics is the current testbed; the long-term goal goes beyond physics.

## Hard requirements
- Learns at deployment: in a new environment it improves from its own interactions, with no offline retraining.
- Learns what its actions do by taking them; the action space is richer than a single push (e.g. aim, power, spin).
  Scope of this requirement (human decision, card 9): it binds the MODEL and the TRAINING MIX AS A WHOLE, not every individual gym in the mix. A gym with a single-scalar action may join the mix provided the mix retains rich-action worlds and the model still faces aim+power; both final tests (billiards potting, pusht_throw placement) are rich-action regardless. Binding consequence: an adopted structural-axis gym is added TO a rich-action mix, never as the sole training gym.
- Transfers: what it learned in training environments carries into an unseen one.
- Input is pixels. State must be recovered from images; ground-truth state is never an input.
- No hand-built physics anywhere in the model: no mass, friction, spin or collision equations in inputs, losses, readouts or planners. Physical parameters must be inferred from interaction.
- Nothing heavy runs on the user's laptop (it overheats and runs out of memory); compute goes to Modal.
- The model must stay task-general (human decision, card 4). It predicts and learns what happens in the world, never a quantity chosen because the success test scores it. Billiards potting is only how we check it, not what it's trained to do.

## Success looks like
A model trained only on other gyms is placed in the native billiards gym (`packages/envs/.../physics/billiards.c`: cue ball, object ball, six pockets), which it has never seen. With up to 10 practice shots and no offline retraining, it pots a ball by striking it with another ball, and:
- its pot rate clearly beats the same model with no practice shots,
- its pot rate clearly beats a naive shooter that aims straight at the object ball,
- its pot rate rises across the practice shots, not only on shot 1.
A textbook geometric shot is reported as a reference ceiling; beating it is not required.

Camera (human decision, card 1): the billiards gym's render resolution is raised above its native 64x32 so balls span several pixels. At 64x32 even a perfect geometric shot pots only 22% from pixels, below a naive shooter's 24%. Raising the resolution is not training or tuning on billiards; the gym stays unseen by any model.

Camera design (human decision, card 2): target 256×128. Test drawing balls with anti-aliased sub-pixel edges first; if that does not clearly help, use plain 256×128 (geometric shot 0.45 vs naive 0.29 there). Plain sizes: 64×32 0.22, 256×128 0.45, 768×384 0.72, true positions 0.91.

## Out of scope
- Non-physics domains (a later run).
- Any training, tuning or model selection on the billiards gym; it stays unseen until the final test.
- Billiards lookalikes in training (human decision, card 3): ball-on-ball collisions are allowed in training, but 4-sided contact worlds with aspect in [1.6, 2.4], exactly 2 balls, and holes are excluded.
- Hand-built physics in the model (see hard requirements).
- Beating the textbook geometric shot.

## Direction after the transfer test (human decision, card 6)
- Train more first, and be 100% sure the failure is not undertraining: train to convergence and show it (learning curves, train/validation gap, saturation), not to a timing budget.
- If it still breaks once undertraining is ruled out, stop this architecture line and try a new one.
- Trying a new line of gyms is allowed: other physics, and baseball was named as a candidate.

## Budget
Modal CPU experiments up to $5 each, $250 total for this run. Anything larger, and any GPU use, needs a card. No heavy local compute.

## Kinds of work
research-ml, architecture, code

## Second unseen test gym (human decision, card 7)
A Push-T variant (throw balls to place a T) is added as a second unseen TEST gym, never a training gym. Billiards remains the success test.
