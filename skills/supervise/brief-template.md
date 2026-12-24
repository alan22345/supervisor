# Brief: <short name>

<!-- Keep the whole brief under about 600 words (6 KB). Every judge and worker reads it on every step. Background, history and long stage definitions go in a separate notes file that workers can open when they need it; link it under Goal. -->

## Goal
<One or two sentences. The thing that must be true when this is done. Judges measure every step against this.>

## Hard requirements
- <A constraint any approach must satisfy. For example: "must adapt to new apartments at run time"; "wins must be attributable to causal structure".>

## Success looks like
<What the human would see or measure that means "done". Concrete: a result, a screen, a number. Name the success metric the judges will track.>

## Claim
<In the human's own words: the sentence they will say to others when this is done. For example: "the model plans the pick", "it learned the apartment's physics from data". The skeptic holds every result to this sentence, not only to the success test.>

## Upset to learn
- <What would make the result worthless to the human if they found it out later. For example: "the arm follows a scripted path and the model only scores it", "the physics is copied from the simulator". Ask the human directly; one line each.>

## Path to success
- <What has to exist before the success test can even run. For example: "an action interface for the test gym", "a training mix with rich actions", "a planner". A step counts as progress only if it moves the success metric or finishes one of these.>

## Carried requirements
<Outside the word cap. Filled by `sv.sh carry <slug> fill` from `carried.md`, which a fresh carry agent (never the one opening the run) writes from earlier runs' `lessons.md`. One line each: `L<n>. do X / don't Y / check Z first | from: <repo>/<slug> step N | why: <why it applies here>`, or `None apply: <reason>`. Judges hold every open line against each proposal. The human strikes a line with a card: `drop L<n>`. Leave this placeholder until the carry agent has run.>

## Builds on
<Optional. Runs in other repos that this run builds on, as `repo/slug`, one per line, or `none`. The carry agent reads this repo's earlier runs plus these; a run in another repo that is not named here is not a carry source.>

## Apply-by
<Optional. A Critical carried item is applied, or dated in the proposal's `Carried:` line (`L<n> by step <k>: <check>`), no later than this step number. Past it the item is OVERDUE and the gate must REDIRECT unless the proposal applies it. Default 5.>

## Out of scope
- <Things not to work on, even if tempting.>

## Budget
<Compute, spend or time the judges may approve without a card. "None" means every spend gets a card.>

## Audit every
<Optional. Step entries between from-scratch audits by the skeptic. Default 5. An audit also runs before the final card.>

## Drift limit
<Steps in a row without the goal moving before the human gets a drift card. Default 5.>

## Kinds of work
<Any of: ui, demo, research-ml, architecture, code>

## Parent
<Optional, lines only: the slug of the run this line belongs to, then the one question the line answers. Goal and Success are copied from the parent, word for word.>

## Worker models
<Optional. Defaults: propose opus, execute sonnet, collect sonnet.>
