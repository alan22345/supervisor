#!/usr/bin/env bash
# Tests for the mechanical drift rules in sv.sh. Run from anywhere:
#   bash tests/sv_test.sh            (tests skills/supervise/scripts/sv.sh)
#   SV=/path/to/sv.sh bash tests/sv_test.sh
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SV=${SV:-$here/../skills/supervise/scripts/sv.sh}
pass=0; fail=0

ok()   { pass=$((pass + 1)); echo "ok   - $1"; }
bad()  { fail=$((fail + 1)); echo "FAIL - $1"; [ $# -gt 1 ] && echo "       $2"; }
last() { tail -n1 .supervisor/runs/"$1"/ledger.md; }

new_run() {
  local run=".supervisor/runs/$1"
  mkdir -p "$run"
  printf '# Brief: t\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\nx\n\n## Drift limit\n%s\n\n## Kinds of work\ncode\n' "${2:-5}" > "$run/brief.md"
  echo 'AUDIT: HOLDS — the model does it' > "$run/ledger.md"; : > "$run/decisions.md"; echo propose > "$run/next"
}
step() { local sk=""; case "$3" in moved*) sk="skeptic: HOLDS | " ;; esac; bash "$SV" ledger "$1" "$2. did a thing → result 1 | gate: GO | review: PASS | ${sk}goal: $3"; }
ends_with() { case "$(last "$1")" in *"$2") ok "$3" ;; *) bad "$3" "got: $(last "$1")" ;; esac; }

base=$(mktemp -d); tmp="$base/rr"; mkdir "$tmp"; export SV_ATLAS_DIR="$tmp/atlas-all"; trap 'rm -rf "$base"' EXIT; cd "$tmp" || exit 1

# --- the counter is computed, never typed ---
new_run main
step main 1 moved >/dev/null;  ends_with main "goal: moved (0)" "moved writes counter 0"
step main 2 flat >/dev/null;   ends_with main "goal: flat (1)" "flat adds 1"
step main 3 "flat (0)" >/dev/null; ends_with main "goal: flat (2)" "a typed counter is replaced by the computed one"
if bash "$SV" ledger main "4. no goal field → x | gate: GO | review: PASS" 2>/dev/null; then
  bad "a step line without a goal field is refused"; else ok "a step line without a goal field is refused"; fi

# --- cards never reset the counter ---
bash "$SV" ledger main "CARD 1: human says keep going" >/dev/null
step main 4 flat >/dev/null;   ends_with main "goal: flat (3)" "a card does not reset the counter"

# --- a closed line counts as a step ---
bash "$SV" ledger main "LINE side-line: closed, no stage passed, USD 6.19 | goal: flat" >/dev/null
ends_with main "goal: flat (4)" "a LINE entry counts toward the counter"

# --- the drift stop fires at the limit and blocks further work ---
out=$(step main 5 flat 2>&1);  ends_with main "goal: flat (5)" "counter reaches the limit"
case "$out" in *"DRIFT STOP"*) ok "drift stop is announced at the limit" ;; *) bad "drift stop is announced at the limit" "got: $out" ;; esac
if bash "$SV" next main propose 2>/dev/null; then bad "next=propose is refused while the drift stop is open"
else ok "next=propose is refused while the drift stop is open"; fi
if bash "$SV" prompt main propose >/dev/null 2>&1; then bad "a propose prompt is refused while the drift stop is open"
else ok "a propose prompt is refused while the drift stop is open"; fi
if bash "$SV" prompt main diagnostician >/dev/null 2>&1; then ok "the diagnostician prompt is still built while the drift stop is open"
else bad "the diagnostician prompt is still built while the drift stop is open"; fi
if bash "$SV" next main card 2>/dev/null; then ok "next=card is allowed while the drift stop is open"
else bad "next=card is allowed while the drift stop is open"; fi

# --- only the human's answer closes a drift card ---
printf 'DRIFT — main\nGoal: x\n' > .supervisor/runs/main/card.md
if bash "$SV" ledger main "CARD 2 (drift): switch, answered under CARD 1 (take the recommended option)" 2>/dev/null; then
  bad "a drift card cannot be logged as answered without answer.md"
else ok "a drift card cannot be logged as answered without answer.md"; fi
printf 'switch to the adapter line\n' > .supervisor/runs/main/answer.md
if bash "$SV" ledger main "CARD 2 (drift): switch to the adapter line" 2>/dev/null; then
  ok "a drift card is logged once answer.md holds the human's answer"
else bad "a drift card is logged once answer.md holds the human's answer"; fi
if bash "$SV" next main propose 2>/dev/null; then ok "next=propose is allowed after the human answered"
else bad "next=propose is allowed after the human answered"; fi
rm -f .supervisor/runs/main/answer.md .supervisor/runs/main/card.md
step main 6 flat >/dev/null;   ends_with main "goal: flat (6)" "a drift card answer does not reset the counter"
for n in 7 8 9; do step main $n flat >/dev/null; done
out=$(step main 10 flat 2>&1)
case "$out" in *"DRIFT STOP"*) ok "the drift stop fires again at twice the limit" ;; *) bad "the drift stop fires again at twice the limit" "got: $out" ;; esac

# --- a drift card raised below the limit (by a cap) also needs the human ---
new_run capped
step capped 1 flat >/dev/null
printf 'DRIFT — capped\nGoal: x\n' > .supervisor/runs/capped/card.md
if bash "$SV" ledger capped "CARD 1 (drift): continue" 2>/dev/null; then
  bad "a pending DRIFT card.md needs answer.md even below the limit"
else ok "a pending DRIFT card.md needs answer.md even below the limit"; fi

# --- a reading that did not hold is retracted ---
new_run retract
step retract 1 moved >/dev/null; step retract 2 flat >/dev/null; step retract 3 flat >/dev/null
step retract 4 moved >/dev/null
step retract 5 "flat, retracts 4" >/dev/null
ends_with retract "goal: flat, retracts 4 (4)" "retracting step 4 counts from the last move that held"
new_run retract2
step retract2 1 moved >/dev/null; step retract2 2 moved >/dev/null; step retract2 3 "flat, retracts 1" >/dev/null
ends_with retract2 "goal: flat, retracts 1 (1)" "a retraction older than a standing move changes nothing"

# --- a line is reminded to report to its parent ---
new_run line
printf '\n## Parent\nmain\n' >> .supervisor/runs/line/brief.md
out=$(bash "$SV" next line done 2>&1)
case "$out" in *"line of 'main'"*LINE*) ok "closing a line prints the parent reminder" ;; *) bad "closing a line prints the parent reminder" "got: $out" ;; esac

# --- workers get the loop for their kind of work ---
new_run taste
bash "$SV" principles taste ui >/dev/null
[ -s .supervisor/runs/taste/work.merged.md ] && ok "principles builds work.merged.md for ui" || bad "principles builds work.merged.md for ui"
mkdir -p .supervisor/runs/taste/proposals; echo "**Step:** polish the goal page" > .supervisor/runs/taste/proposals/step-01.md
pf=$(bash "$SV" prompt taste execute .supervisor/runs/taste/proposals/step-01.md)
grep -q "^## How to work" "$pf" && grep -qi "look" "$pf" && ok "an execute prompt for ui carries the look loop" || bad "an execute prompt for ui carries the look loop"
new_run plain; printf '# Brief: p\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\nx\n\n## Kinds of work\nresearch-ml\n' > .supervisor/runs/plain/brief.md
bash "$SV" principles plain research-ml >/dev/null
pf=$(bash "$SV" prompt plain propose)
grep -q "^## How to work" "$pf" && bad "a research-ml prompt has no How to work section when none is defined" || ok "a research-ml prompt has no How to work section when none is defined"

# --- atlas: import, citations, idempotence, row cap ---
export SV_ATLAS_DIR="$tmp/atlas"
mkdir -p "$tmp/repoA/.supervisor/runs/alpha"; ra="$tmp/repoA/.supervisor/runs/alpha"
printf '# Ledger\n1. tried zebra lever → 0/3 seeds | gate: GO | review: PASS | goal: flat (1)\nDIAGNOSIS: DRIFT: zebra again\n2. other thing → ok | gate: GO | review: PASS | goal: moved (0)\n' > "$ra/ledger.md"
printf '## Step 1 · gate\n\n9. **Verdict:** GO\n\n## Step 1 · reviewer\n\n### 6. Verdict\n\nREWORK: no zebra control\n' > "$ra/decisions.md"
printf 'DONE - alpha\nResult: zebra negative\n' > "$ra/card.md"
out=$(bash "$SV" atlas import "$ra"); case "$out" in "atlas: 6 new rows"*) ok "atlas import counts rows" ;; *) bad "atlas import counts rows" "$out" ;; esac
out=$(bash "$SV" atlas import "$ra"); case "$out" in "atlas: 0 new rows"*) ok "atlas import is idempotent" ;; *) bad "atlas import is idempotent" "$out" ;; esac
hit=$(bash "$SV" atlas search 'zebra lever' | head -n1)
case "$hit" in "[2/2] repoA/alpha step 1 step ledger.md:2: 1. tried zebra lever"*) ok "search cites repo, run, step, file:line" ;; *) bad "search cites repo, run, step, file:line" "$hit" ;; esac
[ "$(sed -n 2p "$ra/ledger.md" | cut -c1-20)" = "1. tried zebra lever" ] && ok "cited ledger line holds the cited text" || bad "cited ledger line holds the cited text"
bash "$SV" atlas search 'rework' | grep -q 'decisions.md:9: reviewer: REWORK: no zebra control' && ok "verdict under a Verdict heading is cited at its own line" || bad "verdict under a Verdict heading is cited at its own line"
[ "$(bash "$SV" atlas search zebra --limit 2 | wc -l)" -eq 3 ] && ok "--limit caps rows and adds one overflow line" || bad "--limit caps rows and adds one overflow line"
[ -z "$(bash "$SV" atlas search zebra --repo nomatch | grep -v '^atlas: no rows')" ] && ok "--repo filters" || bad "--repo filters"
[ "$(bash "$SV" atlas run alpha --limit 1 | wc -l)" -eq 2 ] && ok "atlas run lists one run's rows under the cap" || bad "atlas run lists one run's rows under the cap"
long=$(printf 'x%.0s' $(seq 1 600)); printf '3. %s → r | goal: flat (2)\n' "$long" >> "$ra/ledger.md"
bash "$SV" atlas import "$ra" >/dev/null
[ "$(bash "$SV" atlas search xxxx | head -n1 | wc -c)" -le 250 ] && ok "a long row is cut to one bounded line" || bad "a long row is cut to one bounded line"

# ranked any-term search, --all, folding
r1=$(bash "$SV" atlas search 'zebra other' | head -n2)
case "$r1" in "[1/2]"*) ok "any-term search returns rows matching one term" ;; *) bad "any-term search returns rows matching one term" "$r1" ;; esac
[ "$(bash "$SV" atlas search 'other zebra lever' | head -n1 | cut -c1-5)" = "[2/3]" ] && ok "rows matching more terms rank first" || bad "rows matching more terms rank first"
[ "$(bash "$SV" atlas search 'zebra lever' | sed -n 2p | cut -c1-5)" != "[2/2]" ] && ok "rank order falls to fewer terms matched" || bad "rank order falls to fewer terms matched"
[ "$(bash "$SV" atlas search 'zebra other' --all | grep -vc '^atlas: ')" -eq 0 ] && ok "--all needs every term" || bad "--all needs every term"
[ "$(bash "$SV" atlas search 'zebra lever' --all | grep -vc '^atlas: ')" -ge 1 ] && ok "--all keeps rows holding every term" || bad "--all keeps rows holding every term"
printf '4. gated-LwF_same chain-free → ok | goal: flat (1)\n' >> "$ra/ledger.md"; bash "$SV" atlas import "$ra" >/dev/null
bash "$SV" atlas search 'gated lwf same chain free' --all | grep -q 'gated-LwF_same chain-free' && ok "hyphens and underscores fold to spaces" || bad "hyphens and underscores fold to spaces"
bash "$SV" atlas search 'a b chain' | grep -q '^\[1/1\]' && ok "terms under 2 characters are dropped" || bad "terms under 2 characters are dropped"

# --- atlas record: ledger hook, two cards, non-fatal failure, look-back block ---
export SV_ATLAS_DIR="$tmp/atlas-rec"
new_run rec
printf '## Step 1 · gate\n\nVerdict: GO\n' >> .supervisor/runs/rec/decisions.md
step rec 1 moved >/dev/null
bash "$SV" atlas run rec | grep -q 'ledger.md:2: 1. did a thing' && ok "sv.sh ledger records the new line to the atlas" || bad "sv.sh ledger records the new line to the atlas"
bash "$SV" atlas run rec | grep -q 'decisions.md:3: gate: GO' && ok "ledger record also stores verdict rows" || bad "ledger record also stores verdict rows"
n1=$(wc -l < "$SV_ATLAS_DIR/rows.tsv"); bash "$SV" atlas record rec >/dev/null
[ "$(wc -l < "$SV_ATLAS_DIR/rows.tsv")" -eq "$n1" ] && ok "atlas record is idempotent" || bad "atlas record is idempotent"
age=$(( $(date +%s) - $(cut -f1 "$SV_ATLAS_DIR/rows.tsv" | head -n1) ))
[ "$age" -le 10 ] && ok "recorded rows carry the current time" || bad "recorded rows carry the current time" "age=$age"
rr=.supervisor/runs/rec
for i in 1 2; do
  printf 'DRIFT card %s: stuck on lever %s\n\nOptions: a, b\n' "$i" "$i" > $rr/card.md
  printf '\n## Card %s\n\nDRIFT card %s: stuck on lever %s\n' "$i" "$i" "$i" >> $rr/decisions.md
  printf 'human answer %s: switch\n' "$i" > $rr/answer.md
  printf '\n## Answer %s\n\nhuman answer %s: switch\n' "$i" "$i" >> $rr/decisions.md
  : > $rr/drift.pending
  bash "$SV" ledger rec "CARD $i: human says switch $i" >/dev/null 2>&1; rm -f $rr/answer.md
done
c=$(bash "$SV" atlas run rec --limit 50 | grep -c ' card decisions.md:')
a=$(bash "$SV" atlas run rec --limit 50 | grep -c ' answer decisions.md:')
[ "$c" -eq 2 ] && [ "$a" -eq 2 ] && ok "two cards on one run are both kept, cited in decisions.md" || bad "two cards on one run are both kept, cited in decisions.md" "cards=$c answers=$a"
ln=$(bash "$SV" atlas run rec --limit 50 | grep ' card decisions.md:' | head -n1 | sed 's/.*decisions.md:\([0-9]*\):.*/\1/')
sed -n "${ln}p" $rr/decisions.md | grep -q 'stuck on lever' && ok "a card citation points at the card's text" || bad "a card citation points at the card's text" "line=$ln"
new_run rec2
SV_ATLAS_DIR=/dev/null/nope step rec2 1 moved >/dev/null 2>&1; rc=$?
[ $rc -eq 0 ] && [ "$(wc -l < .supervisor/runs/rec2/ledger.md)" -eq 2 ] && ok "a failed atlas record never fails sv.sh ledger" || bad "a failed atlas record never fails sv.sh ledger" "rc=$rc"
SV_ATLAS_DIR=/dev/null/nope step rec2 2 moved 2>&1 >/dev/null | grep -q 'could not record' && ok "a failed record warns on stderr" || bad "a failed record warns on stderr"
mkdir -p $rr/proposals; echo x > $rr/proposals/step-01.md
lb=1
for role in propose gate execute collect reviewer diagnostician; do
  : > $rr/drift.pending; rm -f $rr/drift.pending
  pf=$(bash "$SV" prompt rec "$role" $rr/proposals/step-01.md 2>&1 | tail -n1)
  nl=$(awk '/^## Look back$/ { on = 1; next } on && /^## / { exit } on && NF' "$pf" | wc -l)
  if ! { [ "$nl" -ge 4 ] && [ "$nl" -le 6 ] && grep -q 'atlas search' "$pf" && grep -q 'atlas run' "$pf" && grep -q -- 'file:line' "$pf"; }; then lb=0; bad "$role prompt has a Look back block of 4-6 lines" "lines=$nl"; fi
done
[ "$lb" -eq 1 ] && ok "every role prompt has a Look back block of at most 6 lines"

# --- lessons out: `next done` needs a lessons.md that passes ---
export SV_ATLAS_DIR="$tmp/atlas-lessons"
lrun() {  # a run with 4 steps: 1 PASS, 2 ESCALATE, 3 PASS (retracted by 4), 4 PASS
  new_run "$1"
  step "$1" 1 moved >/dev/null
  bash "$SV" ledger "$1" "2. tried a thing → no result | gate: GO | review: ESCALATE | goal: flat" >/dev/null
  step "$1" 3 moved >/dev/null
  step "$1" 4 "flat, retracts 3" >/dev/null
}
lw() { printf '%s\n' "$2" > .supervisor/runs/$1/lessons.md; }
good='L1. Action: Check the seed spread first | applies to: any research step | evidence: step 1, 0.70 +- 0.03'
lrun les
if bash "$SV" next les done 2>/dev/null; then bad "done is refused without lessons.md"; else ok "done is refused without lessons.md"; fi
lw les "$good"
if bash "$SV" next les done >/dev/null 2>&1; then bad "done is refused without a final audit after the last step"; else ok "done is refused without a final audit after the last step"; fi
bash "$SV" ledger les "AUDIT: HOLDS — the model does it" >/dev/null
if bash "$SV" next les done >/dev/null 2>&1; then ok "done is accepted with a passing lessons.md"; else bad "done is accepted with a passing lessons.md"; fi
[ "$(bash "$SV" next les)" = done ] && ok "next holds done once accepted" || bad "next holds done once accepted"
refused() {  # refused <name> <lessons text> <expected fragment in the message>
  lrun "$1"; lw "$1" "$2"
  local out; out=$(bash "$SV" next "$1" done 2>&1); local rc=$?
  if [ $rc -ne 0 ] && [ "$(bash "$SV" next "$1")" != done ] && case "$out" in *"$3"*) true ;; *) false ;; esac; then ok "done refused: $4"
  else bad "done refused: $4" "rc=$rc out=$out"; fi
}
refused les_nocite 'L1. Action: Always seed things | applies to: all | evidence: it felt right' "cites no ledger step" "a line that cites nothing"
refused les_nopass "L1. Action: Do x | applies to: all | evidence: step 2, n=1" "step 2 did not have review PASS" "a cited step without review PASS"
refused les_retract "L1. Action: Do x | applies to: all | evidence: step 3, n=1" "step 3 was retracted" "a cited step that was retracted"
refused les_nostep "L1. Action: Do x | applies to: all | evidence: step 9, n=1" "step 9 is not in the ledger" "a cited step not in the ledger"
refused les_noscope "L1. Action: Do x | evidence: step 1, n=1" "no scope" "a lesson with no scope"
refused les_noaction "L1. Do x | applies to: all | evidence: step 1, n=1" "must start \"L<n>. Action:" "a lesson with no Action field"
refused les_actdigit "L1. Action: Do x for 3 seeds | applies to: all | evidence: step 1, n=1" "the Action holds a digit" "a lesson whose Action holds a digit"
refused les_prose "Some prose about step 1" "starts with L<n>." "a line that is not an L<n>. lesson"
many=""; for i in 1 2 3 4 5 6 7 8; do many+="L$i. Action: Do it | applies to: all | evidence: step 1, n=$i"$'\n'; done
lrun les_many; lw les_many "$many"; bash "$SV" lessons check les_many >/dev/null 2>&1 && ok "eight lessons pass (no cap)" || bad "eight lessons pass (no cap)"
out=$(bash "$SV" next les_nocite done 2>&1); case "$out" in *"Always seed things"*) ok "the failing line is printed" ;; *) bad "the failing line is printed" "$out" ;; esac
seven=""; for i in 1 2 3 4 5 6 7; do seven+="L$i. Action: Do it | applies to: all | evidence: step 1, n=$i"$'\n'; done
lrun les7; lw les7 "$seven"; bash "$SV" lessons check les7 >/dev/null 2>&1 && ok "seven lessons pass" || bad "seven lessons pass"
lrun les_none; lw les_none "No lessons: nothing established, one aborted step"; bash "$SV" lessons check les_none >/dev/null 2>&1 && ok "an explicit No lessons line passes" || bad "an explicit No lessons line passes"
lrun les_lines; printf '# Lessons\n\n%s\n' "$good" > .supervisor/runs/les_lines/lessons.md
bash "$SV" lessons check les_lines >/dev/null 2>&1 && ok "headings and blank lines are ignored" || bad "headings and blank lines are ignored"

# --- lessons prompt and reviewer ---
pf=$(bash "$SV" prompt les lessons 2>&1 | tail -n1)
! grep -q 'At most' "$pf" && grep -q 'lessons check' "$pf" && grep -q '\.supervisor/runs/les/lessons.md' "$pf" && ok "the lessons prompt states the format and the check" || bad "the lessons prompt states the format and the check"
pf=$(bash "$SV" prompt les reviewer .supervisor/runs/les/lessons.md 2>&1 | tail -n1)
grep -q 'This output is a lessons file' "$pf" && grep -q 'lessons check: ok' "$pf" && ok "a reviewer prompt on lessons.md carries the lessons checklist and the mechanical result" || bad "a reviewer prompt on lessons.md carries the lessons checklist and the mechanical result"

# --- carry in: first proposal waits for carried.md ---
cbrief() { printf '# Brief: c\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\narm work\n\n## Target\nbilliards\n\n## Carried requirements\n<slot>\n\n## Kinds of work\ncode\n' > .supervisor/runs/$1/brief.md; }
new_run car; cbrief car
mkdir -p .supervisor/runs/src
printf 'L1. Action: Judge one-step loss | applies to: any core | evidence: step 1, n=3\nL2. Action: do X | applies to: any | evidence: step 1, n=3\nL3. Action: Judge loss at 128 rows | applies to: any | evidence: step 1, n=3\nL4. Action: a | applies to: any | evidence: step 1, n=3\nL5. Action: b | applies to: any | evidence: step 1, n=3\nL6. Action: teacher-force | applies to: any | evidence: step 1, n=3\nL7. Action: read the laws | applies to: any | evidence: step 1, n=3\n' > .supervisor/runs/src/lessons.md
if bash "$SV" next car propose 2>/dev/null; then bad "next=propose is refused on a new run without carried.md"; else ok "next=propose is refused on a new run without carried.md"; fi
if bash "$SV" prompt car propose >/dev/null 2>&1; then bad "a first propose prompt is refused without carried.md"; else ok "a first propose prompt is refused without carried.md"; fi
printf 'L1. Judge one-step loss | from: bil\n' > .supervisor/runs/car/carried.md
if bash "$SV" next car propose 2>/dev/null; then bad "a carried line with no reason is refused"; else ok "a carried line with no reason is refused"; fi
printf 'L1. Judge one-step loss | from: cf-relevance-billiards step 4 | why: the arm also rolls out\nL2. Vary the environment | from: cf-e2e-guard-billiards step 6 | why: same sim\n' > .supervisor/runs/car/carried.md
if bash "$SV" next car propose 2>/dev/null; then bad "a carried.md with no tier headers is refused"; else ok "a carried.md with no tier headers is refused"; fi
printf '## Critical\nL1. Action: Judge one-step loss | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L1 | why: the arm also rolls out\n\n## Background\nL2. Vary the environment | from: cf-e2e-guard-billiards step 6 | why: same sim\n' > .supervisor/runs/car/carried.md
bash "$SV" next car propose >/dev/null 2>&1 && ok "next=propose is accepted once carried.md is well formed" || bad "next=propose is accepted once carried.md is well formed"
# carried.md source forms: step N, steps N, M, steps N-M, CARD N all count as a source; none of them is refused
for form in "r/s step 4" "r/s steps 6, 7, 11" "r/s steps 1-2" "r/s steps 33–34" "r/s CARD 21" "r/s steps 6, 7 and CARD 21"; do
  printf '## Critical\nL1. Action: do X | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L2 | why: y\n\n## Background\nL2. do Z | from: %s | why: y\n' "$form" > .supervisor/runs/car/carried.md
  bash "$SV" carry car check >/dev/null 2>&1 && ok "carried source form accepted: $form" || bad "carried source form accepted: $form"
done
printf '## Critical\nL1. Action: do X | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L2 | why: y\n\n## Background\nL2. do Z | from: r/s diagnosis after the drift | why: y\n' > .supervisor/runs/car/carried.md
if bash "$SV" carry car check >/dev/null 2>&1; then bad "a Background source with no step or CARD is refused"; else ok "a Background source with no step or CARD is refused"; fi
printf '## Critical\nL1. Action: Judge one-step loss | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L1 | why: the arm also rolls out\n\n## Background\nL2. Vary the environment | from: cf-e2e-guard-billiards step 6 | why: same sim\n' > .supervisor/runs/car/carried.md
printf '## Critical\nL1. Judge one-step loss | Evidence: step 1, n=3 | from: r step 1 | why: y\n\n## Background\nL2. do Z | from: r/s step 1 | why: y\n' > .supervisor/runs/car/carried.md
cout=$(bash "$SV" carry car check 2>&1); case "$cout" in *'Critical line starts'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical line with no Action is refused" || bad "a Critical line with no Action is refused"
printf '## Critical\nL1. Action: Judge one-step loss | from: r step 1 | why: y\n\n## Background\nL2. do Z | from: r/s step 1 | why: y\n' > .supervisor/runs/car/carried.md
cout=$(bash "$SV" carry car check 2>&1); case "$cout" in *'needs "| Evidence'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical line with no Evidence is refused" || bad "a Critical line with no Evidence is refused"
printf '## Critical\nL1. Action: Judge loss at 128 rows | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L3 | why: y\n\n## Background\nL2. do Z | from: r/s step 1 | why: y\n' > .supervisor/runs/car/carried.md
cout=$(bash "$SV" carry car check 2>&1); case "$cout" in *'Action holds a digit'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical Action with a digit is refused" || bad "a Critical Action with a digit is refused"
printf '## Critical\nL1. Action: Judge one-step loss | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L1 | why: the arm also rolls out\n\n## Background\nL2. Vary the environment | from: cf-e2e-guard-billiards step 6 | why: same sim\n' > .supervisor/runs/car/carried.md
# Copy rule: a Critical Action is byte-equal to the Action of the cited source lessons.md line
cpline() { printf '## Critical\nL1. Action: %s | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: %s | why: y\n\n## Background\nL2. do Z | from: r/s step 1 | why: y\n' "$1" "$2" > .supervisor/runs/car/carried.md; bash "$SV" carry car check 2>&1; }
cpline 'Judge one-step loss' 'rr/src L1' >/dev/null && ok "a Critical Action byte-equal to the cited source line passes" || bad "a Critical Action byte-equal to the cited source line passes"
cout=$(cpline 'Judge one step loss' 'rr/src L1'); case "$cout" in *'not byte-equal'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a reworded Critical Action is refused" || bad "a reworded Critical Action is refused" "$cout"
cpline 'Judge one-step loss' 'rr/src L2' >/dev/null 2>&1 && bad "a Critical Action copied from the wrong line is refused" || ok "a Critical Action copied from the wrong line is refused"
cout=$(cpline 'Judge one-step loss' 'rr/src L9'); case "$cout" in *'has no L9 line'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical line citing a missing source line is refused" || bad "a Critical line citing a missing source line is refused" "$cout"
cout=$(cpline 'Judge one-step loss' 'rr/ghost L1'); case "$cout" in *'no lessons.md for rr/ghost'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical line citing a run with no lessons.md is refused" || bad "a Critical line citing a run with no lessons.md is refused" "$cout"
cout=$(cpline 'Judge one-step loss' 'rr/src step 4'); case "$cout" in *'copies a source lesson'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical line with a step source and no L<m> is refused (goes under Background)" || bad "a Critical line with a step source and no L<m> is refused" "$cout"
printf '## Critical\nL1. Action: Judge one-step loss | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L1 | why: y\n\n## Background\nL2. A reworded lesson only the card states | from: rr/src CARD 7 | why: y\n' > .supervisor/runs/car/carried.md
bash "$SV" carry car check >/dev/null 2>&1 && ok "a Background line with no source lessons.md line passes (worded freely)" || bad "a Background line with no source lessons.md line passes"
# Fits: a Critical line quotes the brief it changes
fitsline() { printf '## Critical\nL1. Action: Judge one-step loss | Evidence: step 1, n=3 | %s | First move: start the arm work in step 1, "arm work" | from: rr/src L1 | why: y\n\n## Background\nL2. do Z | from: r/s step 1 | why: y\n' "$1" > .supervisor/runs/car/carried.md; bash "$SV" carry car check 2>&1; }
cout=$(printf '## Critical\nL1. Action: Judge one-step loss | Evidence: step 1, n=3 | from: rr/src L1 | why: y\n\n## Background\nL2. do Z | from: r/s step 1 | why: y\n' > .supervisor/runs/car/carried.md; bash "$SV" carry car check 2>&1); case "$cout" in *'needs | Fits'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical line with no Fits quote is refused" || bad "a Critical line with no Fits quote is refused" "$cout"
cout=$(fitsline 'Fits: "a sentence the brief never says"'); case "$cout" in *'Fits quote is not in the target brief'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Fits quote not in the brief is refused" || bad "a Fits quote not in the brief is refused" "$cout"
cout=$(fitsline 'Fits: "arm"'); case "$cout" in *'too short'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Fits quote under 8 characters is refused" || bad "a Fits quote under 8 characters is refused" "$cout"
printf '# Brief: c\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\narm work\n\n## Carried requirements\nJudge one-step loss always\n\n## Kinds of work\ncode\n' > .supervisor/runs/car/brief.md
cout=$(fitsline 'Fits: "Judge one-step loss always"'); cbrief car; case "$cout" in *'not in the target brief'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Fits quote taken from the Carried requirements slot is refused" || bad "a Fits quote taken from the Carried requirements slot is refused" "$cout"
fitsline 'Fits: "arm  work"' >/dev/null && ok "a Fits quote with a verbatim brief fragment passes (whitespace squashed)" || bad "a Fits quote with a verbatim brief fragment passes"
# First move: a Critical line names a concrete step 1-5 action and quotes the brief clause it serves
fmline() { printf '## Critical\nL1. Action: Judge one-step loss | Evidence: step 1, n=3 | Fits: "arm work" | %s | from: rr/src L1 | why: y\n\n## Background\nL2. do Z | from: r/s step 1 | why: y\n' "$1" > .supervisor/runs/car/carried.md; bash "$SV" carry car check 2>&1; }
cout=$(fmline 'x: y'); case "$cout" in *'needs | First move'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a Critical line with no First move is refused" || bad "a Critical line with no First move is refused" "$cout"
cout=$(fmline 'First move: run the 3 seeds first'); case "$cout" in *'First move quotes no brief clause'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a First move with no quoted brief clause is refused" || bad "a First move with no quoted brief clause is refused" "$cout"
cout=$(fmline 'First move: run it, "a clause the brief never says"'); case "$cout" in *'First move quote is not in the target brief'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a First move quote not in the brief is refused" || bad "a First move quote not in the brief is refused" "$cout"
cout=$(fmline 'First move: run it, "arm"'); case "$cout" in *'First move quote is too short'*) cm=1 ;; *) cm=0 ;; esac; [ "$cm" = 1 ] && ok "a First move quote under 8 characters is refused" || bad "a First move quote under 8 characters is refused" "$cout"
fmline 'First move: in step 3 run 5 seeds, "arm  work"' >/dev/null && ok "a First move with digits and a verbatim brief quote passes" || bad "a First move with digits and a verbatim brief quote passes"
new_run car_none; cbrief car_none; printf 'None apply: no earlier run touches this\n' > .supervisor/runs/car_none/carried.md
bash "$SV" next car_none propose >/dev/null 2>&1 && ok "\"None apply\" is accepted when stated" || bad "\"None apply\" is accepted when stated"
new_run car_old
bash "$SV" next car_old propose >/dev/null 2>&1 && bash "$SV" prompt car_old propose >/dev/null 2>&1 && ok "a brief without the slot is grandfathered" || bad "a brief without the slot is grandfathered"
new_run car_run; cbrief car_run; step car_run 1 moved >/dev/null
bash "$SV" prompt car_run propose >/dev/null 2>&1 && ok "a run with ledger steps is grandfathered" || bad "a run with ledger steps is grandfathered"

# --- the carry agent's input ---
mkdir -p "$tmp/other/.supervisor/runs/bil"
printf '# Brief: b\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\nbilliards proof of concept\n' > "$tmp/other/.supervisor/runs/bil/brief.md"
printf 'L1. Judge one-step loss | applies to: rollouts | evidence: step 4, 0.1\n' > "$tmp/other/.supervisor/runs/bil/lessons.md"
printf '## CARD 3 (Alan, in chat)\nAlan: "keep the transformer core"\n\n## Step 1 · gate\nnot a human line\n\n**Answer (Alan, verbatim):** vary the physics\n\nnoise after\n\n### Human answer\n\napproved as drafted\n' > "$tmp/other/.supervisor/runs/bil/decisions.md"
printf '1. did it | gate: GO | review: PASS | goal: moved\n' > "$tmp/other/.supervisor/runs/bil/ledger.md"
printf '# Brief: u\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\nunrelated welt work\n' > .supervisor/runs/les/brief.md
new_run cin; cbrief cin
# a cross-repo word match is NOT a source: the brief must name the run in "Builds on"
cf=$(SV_CARRY_ROOTS="$tmp/other" bash "$SV" carry cin 2>&1 | tail -n1)
grep -q 'other/.supervisor/runs/bil' "$cf" && bad "carry pool: a cross-repo word match is excluded" || ok "carry pool: a cross-repo word match is excluded"
printf '# Brief: c\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\narm work\n\n## Target\nbilliards\n\n## Builds on\nnone\n\n## Carried requirements\n<slot>\n' > .supervisor/runs/cin/brief.md
cf=$(SV_CARRY_ROOTS="$tmp/other" bash "$SV" carry cin 2>&1 | tail -n1)
grep -q 'other/.supervisor/runs/bil' "$cf" && bad "carry pool: Builds on none excludes the cross-repo run" || ok "carry pool: Builds on none excludes the cross-repo run"
printf '# Brief: c\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\narm work\n\n## Target\nbilliards\n\n## Builds on\n- `other/bil`\n\n## Carried requirements\n<slot>\n' > .supervisor/runs/cin/brief.md
cf=$(SV_CARRY_ROOTS="$tmp/other" bash "$SV" carry cin 2>&1 | tail -n1)
grep -q 'other/.supervisor/runs/bil/ledger.md' "$cf" && ok "carry pool: a run named in Builds on is included" || bad "carry pool: a run named in Builds on is included"
grep -q 'None apply' "$cf" && ok "carry prompt requires None apply to be stated (empty-pool case)" || bad "carry prompt requires None apply to be stated"
cbrief cin
printf '# Brief: c\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\narm work\n\n## Target\nbilliards\n\n## Builds on\nother/bil\n\n## Carried requirements\n<slot>\n\n## Kinds of work\ncode\n' > .supervisor/runs/cin/brief.md
cf=$(SV_CARRY_ROOTS="$tmp/other" bash "$SV" carry cin 2>&1 | tail -n1)
[ "$cf" = ".supervisor/runs/cin/.prompts/carry.md" ] && ok "carry prints the carry prompt path" || bad "carry prints the carry prompt path" "$cf"
grep -q '^## Target brief' "$cf" && grep -q 'arm work' "$cf" && ok "the carry prompt holds the draft brief" || bad "the carry prompt holds the draft brief"
grep -q 'other/.supervisor/runs/bil/ledger.md' "$cf" && grep -q 'other/.supervisor/runs/bil/decisions.md' "$cf" && grep -q 'other/.supervisor/runs/bil/lessons.md' "$cf" && ok "the carry prompt gives paths to the source run's ledger, decisions and lessons" || bad "the carry prompt gives paths to the source run's ledger, decisions and lessons"
grep -q 'keep the transformer core' "$cf" && grep -q 'vary the physics' "$cf" && grep -q 'approved as drafted' "$cf" && ! grep -q 'not a human line' "$cf" && ! grep -q 'noise after' "$cf" && ok "the carry prompt holds every human answer inline and nothing else from decisions.md" || bad "the carry prompt holds every human answer inline and nothing else from decisions.md"
grep -q '## Critical' "$cf" && grep -q '## Background' "$cf" && grep -q 'no cap' "$cf" && ok "the carry prompt asks for critical and background tiers" || bad "the carry prompt asks for critical and background tiers"
grep -q 'First move' "$cf" && ok "the carry prompt asks for a First move on each Critical line" || bad "the carry prompt asks for a First move on each Critical line"
grep -q -- '^### other/bil: billiards proof of concept' "$cf" && ! grep -q -- '/les: unrelated' "$cf" && ok "runs whose brief names the target are listed, others are not" || bad "runs whose brief names the target are listed, others are not"
grep -q 'None apply: <reason>' "$cf" && grep -q 'did not open this run' "$cf" && ok "the carry prompt names a fresh agent and requires 'None apply' to be stated" || bad "the carry prompt names a fresh agent and requires 'None apply' to be stated"
bash "$SV" next cin propose >/dev/null 2>&1 && bad "carry prompt alone does not open the first proposal" || ok "carry prompt alone does not open the first proposal"
bash "$SV" carry car fill >/dev/null 2>&1; grep -q '^L1. Action: Judge one-step loss' .supervisor/runs/car/brief.md && ! grep -q '<slot>' .supervisor/runs/car/brief.md && grep -q '^## Kinds of work' .supervisor/runs/car/brief.md && ok "carry fill puts carried.md into the brief slot" || bad "carry fill puts carried.md into the brief slot"

# --- carried requirements in prompts, open until applied or dropped ---
open_ids() { bash "$SV" carry "$1" open | paste -sd, -; }
[ "$(open_ids car)" = "L1,L2" ] && ok "both carried items start open" || bad "both carried items start open" "$(open_ids car)"
step car 1 moved >/dev/null
[ "$(open_ids car)" = "L1,L2" ] && ok "a step that applies nothing closes nothing" || bad "a step that applies nothing closes nothing"
bash "$SV" ledger car "2. used the one-step loss, applies L1 → result 2 | gate: GO | review: PASS | skeptic: HOLDS | goal: moved" >/dev/null
[ "$(open_ids car)" = "L2" ] && ok "a PASS step line 'applies L1' closes L1" || bad "a PASS step line 'applies L1' closes L1" "$(open_ids car)"
bash "$SV" ledger car "3. tried L2, applies L2 → nothing | gate: GO | review: ESCALATE | goal: flat" >/dev/null
[ "$(open_ids car)" = "L2" ] && ok "a step that did not PASS does not close an item" || bad "a step that did not PASS does not close an item"
mkdir -p .supervisor/runs/car/proposals; echo x > .supervisor/runs/car/proposals/step-04.md
pp=$(bash "$SV" prompt car propose | tail -n1); gp=$(bash "$SV" prompt car gate .supervisor/runs/car/proposals/step-04.md | tail -n1); dp=$(bash "$SV" prompt car diagnostician | tail -n1)
grep -q '^## Carried requirements' "$pp" && grep -q 'Open (not yet applied or dropped): none\. Only the Critical tier is open' "$pp" && ok "the propose prompt lists carried.md; only Critical items count as open (L2 is Background)" || bad "the propose prompt lists carried.md; only Critical items count as open (L2 is Background)"
grep -q 'Carried: L1 honoured, L3 ignored' "$gp" && grep -q 'REDIRECT' "$gp" && ok "the gate prompt asks for the Carried line and REDIRECTs unexplained ignoring" || bad "the gate prompt asks for the Carried line and REDIRECTs unexplained ignoring"
grep -q 'first suspects' "$dp" && grep -q 'Open (not yet applied or dropped): none' "$dp" && ok "the diagnostician prompt gets the open items as first suspects" || bad "the diagnostician prompt gets the open items as first suspects"
ep=$(bash "$SV" prompt car execute .supervisor/runs/car/proposals/step-04.md | tail -n1)
grep -q 'Open (not yet applied' "$ep" && bad "the execute prompt does not carry the block" || ok "the execute prompt does not carry the block"
printf 'answer\n' > .supervisor/runs/car/answer.md
bash "$SV" ledger car "CARD 1: human says drop L2, not relevant to the arm" >/dev/null
[ -z "$(open_ids car)" ] && ok "a CARD line 'drop L2' closes L2" || bad "a CARD line 'drop L2' closes L2" "$(open_ids car)"
bash "$SV" prompt car propose | tail -n1 | xargs grep -q 'Open (not yet applied or dropped): none' && ok "the prompt says none open once all are closed" || bad "the prompt says none open once all are closed"
new_run car_multi; cbrief car_multi
printf '## Critical\nL1. Action: a | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L4 | why: x\nL2. Action: b | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L5 | why: x\n## Background\nL3. c | from: r step 1 | why: x\n' > .supervisor/runs/car_multi/carried.md
bash "$SV" ledger car_multi "1. did a and b, applies L1, L3 → ok | gate: GO | review: PASS | skeptic: HOLDS | goal: moved" >/dev/null
[ "$(open_ids car_multi)" = "L2" ] && ok "'applies L1, L3' closes both" || bad "'applies L1, L3' closes both" "$(open_ids car_multi)"

# --- Critical lessons: apply, or date a plan inside the Apply-by window (carry due) ---
new_run due; printf '# Brief: c\n\n## Claim\nthe model does it\n\n## Upset to learn\n- it is scripted\n\n## Audit every\n99\n\n## Goal\narm work\n\n## Carried requirements\n<slot>\n\n## Apply-by\n3\n\n## Drift limit\n9\n\n## Kinds of work\ncode\n' > .supervisor/runs/due/brief.md
printf '## Critical\nL1. Action: teacher-force | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L6 | why: x\nL2. Action: read the laws | Evidence: step 1, n=3 | Fits: "arm work" | First move: start the arm work in step 1, "arm work" | from: rr/src L7 | why: x\n\n## Background\nL3. vary env | from: r step 3 | why: x\n' > .supervisor/runs/due/carried.md
dp1=.supervisor/runs/due/p1.md
due() { bash "$SV" carry due "$1" "$2" >/dev/null 2>&1; }
printf 'Plan: teacher-force the core and read the law slopes.\nCarried: L1 applied: "teacher-force the core", L2 applied: "read the law slopes"\n' > $dp1
due due $dp1 && ok "carry due: every Critical item applied with a quote found in the body passes" || bad "carry due: every Critical item applied with a quote found in the body passes"
printf 'Plan: teacher-force the core and read the law slopes.\nCarried: L1 applied: "teacher-force the core", L2 by step 3: law table reads slopes in and out of range\n' > $dp1
due due $dp1 && ok "carry due: a Critical item dated by step k with a check passes" || bad "carry due: a Critical item dated by step k with a check passes"
printf 'Plan: teacher-force the core and read the law slopes.\nCarried:\n- L1 applied: "teacher-force the core"\n- L2 applied (partly; conservation not applicable): "read the law slopes"\n\nMore plan.\n' > $dp1
due due $dp1 && ok "carry due: a bulleted Carried block and a partly-applied item pass" || bad "carry due: a bulleted Carried block and a partly-applied item pass"
printf 'Plan: teacher-force the core and read the law slopes.\nCarried: L1 applied, L2 applied\n' > $dp1
due due $dp1 && bad "carry due: 'applied' with no quote is refused" || ok "carry due: 'applied' with no quote is refused"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core", L2 applied: "read the law slopes in range"\n' > $dp1
due due $dp1 && bad "carry due: an applied quote that is not in the proposal body is refused" || ok "carry due: an applied quote that is not in the proposal body is refused"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core", L2 applied: "Carried: L2 applied"\n' > $dp1
due due $dp1 && bad "carry due: a quote that only appears in the Carried block is refused" || ok "carry due: a quote that only appears in the Carried block is refused"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core"\n' > $dp1
due due $dp1 && bad "carry due: a Critical item with no entry is refused" || ok "carry due: a Critical item with no entry is refused"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core", L2 not applicable here, later\n' > $dp1
due due $dp1 && bad "carry due: a bare 'not applicable' is refused" || ok "carry due: a bare 'not applicable' is refused"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core", L2 not yet applied, wait for the core\n' > $dp1
due due $dp1 && bad "carry due: 'not yet applied' is refused" || ok "carry due: 'not yet applied' is refused"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core", L2 by step 4: law table\n' > $dp1
due due $dp1 && bad "carry due: a plan past the window is refused" || ok "carry due: a plan past the window is refused"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core", L2 by step 2\n' > $dp1
due due $dp1 && bad "carry due: a plan with no check is refused" || ok "carry due: a plan with no check is refused"
printf 'Plan.\nNo carried line at all.\n' > $dp1
due due $dp1 && bad "carry due: a proposal with no Carried line is refused" || ok "carry due: a proposal with no Carried line is refused"
printf 'Plan: teacher-force the core and read the law slopes.\nCarried: L1 applied: "teacher-force the core", L2 applied: "read the law slopes"\n' > $dp1
bash "$SV" prompt due gate $dp1 >/dev/null 2>&1 && ok "the gate prompt is built for a proposal that passes carry due" || bad "the gate prompt is built for a proposal that passes carry due"
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core"\n' > $dp1
bash "$SV" prompt due gate $dp1 >/dev/null 2>&1 && bad "the gate prompt is refused for a proposal that fails carry due" || ok "the gate prompt is refused for a proposal that fails carry due"
dpp=$(bash "$SV" prompt due propose | tail -n1)
grep -q 'Open (not yet applied or dropped): L1, L2\.' "$dpp" && grep -q 'no later than step 3' "$dpp" && ! grep -q 'OVERDUE' "$dpp" && ok "the propose prompt shows the Critical open list, the dated-plan rule and the window; nothing overdue" || bad "the propose prompt shows the Critical open list, the dated-plan rule and the window; nothing overdue"
step due 1 flat >/dev/null; step due 2 flat >/dev/null
dpp=$(bash "$SV" prompt due propose | tail -n1); grep -q 'OVERDUE' "$dpp" && bad "no item is overdue before the window has passed" || ok "no item is overdue before the window has passed (2 of 3 steps done)"
step due 3 flat >/dev/null
printf 'Plan: teacher-force the core.\nCarried: L1 applied: "teacher-force the core", L2 by step 3: law table\n' > $dp1
due due $dp1 && bad "carry due: an overdue item cannot be planned again" || ok "carry due: an overdue item cannot be planned again"
printf 'Plan: teacher-force the core and read the law slopes.\nCarried: L1 applied: "teacher-force the core", L2 applied: "read the law slopes"\n' > $dp1
due due $dp1 && ok "carry due: an overdue item passes when the proposal applies it" || bad "carry due: an overdue item passes when the proposal applies it"
mkdir -p .supervisor/runs/due/proposals; echo x > .supervisor/runs/due/proposals/step-04.md
dpp=$(bash "$SV" prompt due propose | tail -n1); dgp=$(bash "$SV" prompt due gate $dp1 | tail -n1)
grep -q 'OVERDUE (past the Apply-by window, step 3): L1, L2\.' "$dpp" && grep -q 'must apply it' "$dpp" && ok "the propose prompt marks the overdue items and demands them applied" || bad "the propose prompt marks the overdue items and demands them applied"
grep -q 'OVERDUE items (L1, L2)' "$dgp" && grep -q 'must REDIRECT' "$dgp" && ok "the gate prompt marks the overdue items and must REDIRECT unless applied" || bad "the gate prompt marks the overdue items and must REDIRECT unless applied"
bash "$SV" ledger due "4. applied L1 and L2, applies L1, L2 → ok | gate: GO | review: PASS | skeptic: HOLDS | goal: moved" >/dev/null
[ "$(bash "$SV" carry due open)" = "L3" ] && ok "a PASS step line closes the Critical items (Background L3 stays listed by carry open)" || bad "a PASS step line closes the Critical items"
bash "$SV" prompt due propose | tail -n1 | xargs grep -q 'Open (not yet applied or dropped): none' && ok "applied Critical items leave the open list and the overdue mark" || bad "applied Critical items leave the open list and the overdue mark"


# --- belief check: the skeptic, audits and the claim stop ---
new_run bel
if bash "$SV" ledger bel "1. did a thing → 9/10 | gate: GO | review: PASS | goal: moved" 2>/dev/null; then
  bad "goal: moved without a skeptic verdict is refused"; else ok "goal: moved without a skeptic verdict is refused"; fi
if bash "$SV" ledger bel "1. did a thing → 9/10 | gate: GO | review: PASS | skeptic: BROKEN | goal: moved" 2>/dev/null; then
  bad "goal: moved with skeptic BROKEN is refused"; else ok "goal: moved with skeptic BROKEN is refused"; fi
bash "$SV" ledger bel "1. did a thing → 9/10 | gate: GO | review: PASS | skeptic: HOLDS | goal: moved" >/dev/null && ok "goal: moved with skeptic HOLDS is logged" || bad "goal: moved with skeptic HOLDS is logged"
if bash "$SV" ledger bel "2. SELF-ANSWERED: ship the scripted path → 95/100 | goal: flat" 2>/dev/null; then
  bad "a self-answered ledger entry is refused"; else ok "a self-answered ledger entry is refused"; fi
out=$(bash "$SV" ledger bel "2. stacking → 95/100 core off | gate: GO | review: PASS | skeptic: BROKEN | goal: flat" 2>&1)
case "$out" in *"CLAIM STOP"*) ok "skeptic BROKEN on a step opens a claim stop" ;; *) bad "skeptic BROKEN on a step opens a claim stop" "got: $out" ;; esac
bash "$SV" next bel propose 2>/dev/null && bad "next=propose is refused while a claim stop is open" || ok "next=propose is refused while a claim stop is open"
bash "$SV" next bel done 2>/dev/null && bad "next=done is refused while a claim stop is open" || ok "next=done is refused while a claim stop is open"
bash "$SV" prompt bel propose >/dev/null 2>&1 && bad "a propose prompt is refused while a claim stop is open" || ok "a propose prompt is refused while a claim stop is open"
bash "$SV" prompt bel skeptic audit >/dev/null 2>&1 && ok "the skeptic prompt is still built while a claim stop is open" || bad "the skeptic prompt is still built while a claim stop is open"
printf 'CLAIM — bel\n' > .supervisor/runs/bel/card.md
bash "$SV" ledger bel "CARD 1: answered under the standing night instruction" 2>/dev/null && bad "a claim card cannot be logged without the human's answer.md" || ok "a claim card cannot be logged without the human's answer.md"
printf 'change the claim: core scores a scripted path\n' > .supervisor/runs/bel/answer.md
bash "$SV" ledger bel "CARD 1: change the claim: core scores a scripted path" >/dev/null 2>&1 && [ ! -e .supervisor/runs/bel/claim.pending ] && ok "the human's answer closes the claim stop" || bad "the human's answer closes the claim stop"
rm -f .supervisor/runs/bel/answer.md .supervisor/runs/bel/card.md
out=$(bash "$SV" ledger bel "AUDIT: BROKEN — the core is a passenger; eyes plus a fixed path do the pick" 2>&1)
case "$out" in *"CLAIM STOP"*) ok "an audit that is BROKEN opens a claim stop" ;; *) bad "an audit that is BROKEN opens a claim stop" "got: $out" ;; esac
bash "$SV" ledger bel "AUDIT: looks fine" 2>/dev/null && bad "a malformed audit line is refused" || ok "a malformed audit line is refused"
p=$(bash "$SV" prompt bel skeptic audit 2>/dev/null | tail -n1)
grep -q '^## Ledger' "$p" && bad "the audit prompt leaves out the ledger" || ok "the audit prompt leaves out the ledger"
grep -q 'Claim as it stands line' "$p" && ok "the audit prompt asks for the claim line and verdict" || bad "the audit prompt asks for the claim line and verdict"
mkdir -p .supervisor/runs/bel/outputs/step-03; echo 'placed 95/100' > .supervisor/runs/bel/outputs/step-03/summary.md
p=$(bash "$SV" prompt bel skeptic .supervisor/runs/bel/outputs/step-03/summary.md 2>/dev/null | tail -n1)
grep -q '^## Ledger' "$p" && grep -q 'a lead, not evidence' "$p" && grep -q '· skeptic$' "$p" && ok "the step skeptic prompt has the ledger, the summary as a lead, and a skeptic heading" || bad "the step skeptic prompt has the ledger, the summary as a lead, and a skeptic heading"

# no Claim in the brief, or no claim check yet → no first step
new_run noclaim; printf '# Brief: n\n\n## Goal\nx\n\n## Kinds of work\ncode\n' > .supervisor/runs/noclaim/brief.md; : > .supervisor/runs/noclaim/ledger.md
out=$(bash "$SV" prompt noclaim propose 2>&1 >/dev/null); rc=$?
[ $rc -eq 0 ] && case "$out" in *"advisory"*) true ;; *) false ;; esac && ok "a run opened before v0.8 (no Claim section) is never blocked, only warned" || bad "a run opened before v0.8 (no Claim section) is never blocked, only warned" "rc=$rc $out"
bash "$SV" ledger noclaim "1. did it → 9/10 | gate: GO | review: PASS | goal: moved" >/dev/null 2>&1 && ok "a pre-v0.8 run may still log goal: moved without a skeptic (warned)" || bad "a pre-v0.8 run may still log goal: moved without a skeptic (warned)"
bash "$SV" ledger noclaim "2. did it → 9/10 | gate: GO | review: PASS | skeptic: BROKEN | goal: flat" 2>&1 | grep -q "CLAIM STOP" && ok "a pre-v0.8 run still stops when a skeptic it ran says BROKEN" || bad "a pre-v0.8 run still stops when a skeptic it ran says BROKEN"
printf '# Brief: n\n\n## Goal\nx\n\n## Claim\n<In the human words>\n\n## Kinds of work\ncode\n' > .supervisor/runs/noclaim/brief.md
bash "$SV" prompt noclaim propose >/dev/null 2>&1 && bad "the template placeholder does not count as a Claim" || ok "the template placeholder does not count as a Claim"
new_run nocheck; : > .supervisor/runs/nocheck/ledger.md
bash "$SV" prompt nocheck propose >/dev/null 2>&1 && bad "no first propose before the claim check" || ok "no first propose before the claim check"

# audits come due every N step entries
new_run cad; sed -i.bak 's/^99$/2/' .supervisor/runs/cad/brief.md
step cad 1 flat >/dev/null; bash "$SV" prompt cad propose >/dev/null 2>&1 && ok "propose allowed before an audit is due" || bad "propose allowed before an audit is due"
step cad 2 flat >/dev/null; bash "$SV" prompt cad propose >/dev/null 2>&1 && bad "propose refused when an audit is due" || ok "propose refused when an audit is due"
bash "$SV" next cad propose 2>/dev/null && bad "next=propose refused when an audit is due" || ok "next=propose refused when an audit is due"
bash "$SV" ledger cad "AUDIT: HOLDS — the model does it" >/dev/null
bash "$SV" prompt cad propose >/dev/null 2>&1 && ok "an audit that holds lets the run go on" || bad "an audit that holds lets the run go on"
grep -c 'goal:' .supervisor/runs/cad/ledger.md | grep -q '^2$' && step cad 3 flat >/dev/null && tail -n1 .supervisor/runs/cad/ledger.md | grep -q 'goal: flat (3)$' && ok "audit lines never touch the drift counter" || bad "audit lines never touch the drift counter" "got: $(tail -n1 .supervisor/runs/cad/ledger.md)"

# an unjudged source run (ledger, no decisions.md) is marked in the carry prompt
mkdir -p .supervisor/runs/unj; printf '# Brief: u\n\n## Goal\nbilliards scripted pick\n' > .supervisor/runs/unj/brief.md
printf '1. scripted path → 100/100 | goal: moved (0)\n' > .supervisor/runs/unj/ledger.md
new_run tgt; printf '# Brief: c\n\n## Goal\narm work\n\n## Target\nbilliards\n\n## Carried requirements\n<slot>\n' > .supervisor/runs/tgt/brief.md
cp=$(bash "$SV" carry tgt 2>/dev/null | tail -n1); grep -q 'UNJUDGED' "$cp" && ok "carry marks a source run that no judge ever read as UNJUDGED" || bad "carry marks a source run that no judge ever read as UNJUDGED"

grep -q '^## Claim' "$here/../skills/supervise/brief-template.md" && grep -q '^## Upset to learn' "$here/../skills/supervise/brief-template.md" && ok "brief-template has Claim and Upset to learn" || bad "brief-template has Claim and Upset to learn"

# --- the brief template has the slot, outside the word cap ---
grep -q '^## Carried requirements' "$here/../skills/supervise/brief-template.md" && grep -qi 'outside the word cap' "$here/../skills/supervise/brief-template.md" && ok "brief-template has a Carried requirements slot outside the word cap" || bad "brief-template has a Carried requirements slot outside the word cap"

echo; echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
