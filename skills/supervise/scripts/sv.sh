#!/usr/bin/env bash
# Mechanical helpers for the supervise skill. The dispatcher calls these so it
# never retypes files into its own context.
#
#   sv.sh principles <slug> <kind>...          merge principle files into principles.merged.md, and the
#                                              per-kind worker instructions (<kind>.work.md) into work.merged.md
#   sv.sh prompt <slug> <role> [item] [--feedback-stdin]
#                                              assemble a judge/worker prompt file, print its path
#   sv.sh ledger <slug> <line>                 append one ledger line: enforces the length cap, computes
#                                              the drift counter, announces the drift stop
#   sv.sh next <slug> [value]                  read or set the run's next phase (refused while a drift or claim stop is open)
#   sv.sh prompt <slug> skeptic <summary.md|audit>   the skeptic on a step's result, or a from-scratch audit (also the claim check at open)
#   sv.sh atlas record <slug>                  store the run's new ledger, verdict and card rows (sv.sh ledger calls it)
#   sv.sh atlas import <run dir>...            backfill the cross-repo look-back store from existing runs (idempotent)
#   sv.sh atlas search '<terms>' [--repo R] [--run S] [--since YYYY-MM-DD] [--limit N] [--all]
#                                              cited rows, any term matches, ranked by terms matched then newest; --all = every term (default 20)
#   sv.sh atlas run <slug> [--repo R] [--limit N]   every stored row of one run
#   sv.sh loop <slug> [claude args...]         run the supervision loop, one fresh session per chunk
#   sv.sh lessons check <slug>                 check lessons.md: each line cites `step N` that has review PASS
#                                              and no later retraction, and says `applies to:`. `next <slug> done` needs it to pass
#   sv.sh carry <slug>                         build .prompts/carry.md for a fresh carry agent (draft brief + lessons index)
#   sv.sh carry <slug> due <proposal>          refuse a proposal that does not apply or date-plan every open Critical item (Apply-by window)
#   sv.sh carry <slug> check|open|fill         check carried.md; list open items (not applied, not dropped); copy it into the brief slot
#
# Roles: gate, reviewer, diagnostician, skeptic (judges); propose, execute, collect, lessons (workers).
# Paths are relative to the project root, where .supervisor/ lives.

set -uo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STEP_CAP=300
NOTE_CAP=400
BRIEF_WARN_BYTES=6000
PRINCIPLES_WARN_BYTES=6000
DRIFT_LIMIT_DEFAULT=5
AUDIT_EVERY_DEFAULT=5

die() { echo "sv: $*" >&2; exit 1; }
run_dir() { local r=".supervisor/runs/$1"; [ -d "$r" ] || die "no run at $r"; echo "$r"; }

next_step() {
  local last
  last=$(grep -E '^[0-9]+\. ' "$1/ledger.md" 2>/dev/null | tail -n1 | cut -d. -f1)
  echo $(( ${last:-0} + 1 ))
}

# The next free "## Step N · role" heading in decisions.md, numbered on repeats.
decision_heading() {
  local run=$1 step=$2 role=$3 n
  n=$(grep -cE "^## Step $step · $role( #[0-9]+)?$" "$run/decisions.md" 2>/dev/null)
  if [ "${n:-0}" -eq 0 ]; then echo "## Step $step · $role"; else echo "## Step $step · $role #$((n + 1))"; fi
}

latest_diagnosis() {
  awk '/^## Step [0-9]+ · diagnostician/ { buf = ""; on = 1 }
       /^## / && !/diagnostician/ { on = 0 }
       on { buf = buf $0 "\n" }
       END { printf "%s", buf }' "$1/decisions.md" 2>/dev/null
}

section() { printf '\n## %s\n\n' "$1"; }

# First line of a "## <name>" section in the brief.
brief_field() {
  awk -v name="$2" '$0 == "## " name { on = 1; next } /^## / { on = 0 } on && NF { print; exit }' "$1/brief.md" 2>/dev/null
}

drift_limit() {
  local n; n=$(brief_field "$1" "Drift limit" | grep -oE '[0-9]+' | head -n1)
  echo "${n:-$DRIFT_LIMIT_DEFAULT}"
}

# A drift stop is open from the entry that reached the limit until the human's answer is logged.
# A drift card raised early by a cap counts too.
drift_card_open() { [ -e "$1/drift.pending" ] || head -n1 "$1/card.md" 2>/dev/null | grep -q '^DRIFT'; }

# ---- belief check: the skeptic, audits and the claim stop ----------------------------------
# A claim stop is open from a skeptic BROKEN/UNTESTED (step or audit) until the human's answer is logged.
claim_card_open() { [ -e "$1/claim.pending" ] || head -n1 "$1/card.md" 2>/dev/null | grep -q '^CLAIM'; }
human_stop_open() { drift_card_open "$1" || claim_card_open "$1"; }
stop_message() {
  if [ -e "$1/claim.pending" ]; then
    echo "a claim stop is open on this run: the skeptic found the result is not what the human would believe. Write the claim card from the skeptic's output, set next to card and wait for the human's answer."
  else
    echo "a drift stop is open on this run. Run the diagnostician, write the drift card, set next to card and wait for the human's answer."
  fi
}
has_claim() { grep -q '^## Claim[[:space:]]*$' "$1/brief.md" 2>/dev/null && [ -n "$(brief_field "$1" "Claim" | grep -v '^<')" ]; }
audit_every() {
  local n; n=$(brief_field "$1" "Audit every" | grep -oE '[0-9]+' | head -n1)
  echo "${n:-$AUDIT_EVERY_DEFAULT}"
}
# Step and LINE entries since the last AUDIT line (all of them if there is none).
since_audit() {
  awk '/^AUDIT:/ { n = 0; next } /^([0-9]+[a-z]?\. |LINE )/ { n++ } END { print n + 0 }' "$1/ledger.md" 2>/dev/null
}
has_audit() { grep -q '^AUDIT:' "$1/ledger.md" 2>/dev/null; }
# 0 when the run may take a new step: the brief has a Claim, the claim check ran, no audit is due.
# A brief without a ## Claim section predates the belief check (v0.8): it is never blocked, only warned.
legacy_brief() { ! grep -q '^## Claim[[:space:]]*$' "$1/brief.md" 2>/dev/null; }
legacy_warn() { echo "sv: warning: this brief has no ## Claim (opened before v0.8), so the belief check is advisory here. Card the human once to add ## Claim and ## Upset to learn in their words; from then on the skeptic's rules bind." >&2; }
belief_ready() {
  local run=$1
  legacy_brief "$run" && { legacy_warn; return 0; }
  has_claim "$run" || { echo "sv: the brief has no Claim filled in. Ask the human for the sentence they will say when this is done, and what they would be upset to learn, then add ## Claim and ## Upset to learn to brief.md in their words." >&2; return 1; }
  has_audit "$run" || { echo "sv: the claim check has not run. Spawn the skeptic on 'sv.sh prompt <slug> skeptic audit' and log its verdict as 'AUDIT: <verdict> — <claim as it stands>' before the first step." >&2; return 1; }
  local due; due=$(since_audit "$run")
  [ "$due" -ge "$(audit_every "$run")" ] && { echo "sv: an audit is due ($due step entries since the last one). Spawn the skeptic on 'sv.sh prompt <slug> skeptic audit' and log 'AUDIT: <verdict> — <claim as it stands>'." >&2; return 1; }
  return 0
}
# 'next done' needs an AUDIT that HOLDS, after the last step entry.
final_audit_ok() {
  awk '/^([0-9]+[a-z]?\. |LINE )/ { ok = 0 } /^AUDIT: HOLDS/ { ok = 1 } /^AUDIT: (BROKEN|UNTESTED)/ { ok = 0 } END { exit ok ? 0 : 1 }' "$1/ledger.md" 2>/dev/null
}

# The counter for a new step or LINE entry: 0 when the goal moved, otherwise one more than the
# last counted entry. Cards, notes and diagnoses never change it. "flat, retracts M" counts from
# the last move before step M, unless a later move still stands. A human ruling logged as
# "CARD <n>: RESET drift counter ..." (only from the human's own answer) sets it back to 0.
drift_counter() {
  awk -v goal="$2" '
    function counter(line) { return match(line, /\([0-9]+\)[ \t]*$/) ? substr(line, RSTART + 1) + 0 : 0 }
    BEGIN { if (match(goal, /retracts [0-9]+[a-z]?/)) retract = substr(goal, RSTART + 9, RLENGTH - 9) }
    /^CARD [0-9]+: RESET drift counter/ { prev = 0; seen = 0; next }
    /^([0-9]+[a-z]?\. |LINE )/ {
      if (retract != "" && index($0, retract ". ") == 1) { seen = 1; base = prev; since = 0 }
      else if (seen && /\| goal: moved/) later_move = 1
      if (seen) since++
      prev = counter($0)
    }
    END {
      if (goal ~ /^moved/) print 0
      else if (seen && !later_move) print base + since + 1
      else print prev + 1
    }' "$1/ledger.md"
}

# ---- lessons out, carry in ----------------------------------------------------------------
# A step line "qualifies" as evidence when its review ended in PASS (REWORK then PASS counts).
STEP_PASS_RE='review: (REWORK[^|A-Z]*)?PASS'

has_steps() { grep -qE '^[0-9]+[a-z]?\. ' "$1/ledger.md" 2>/dev/null; }

# Check lessons.md. Prints each failing line to stderr as "lessons.md line N: reason: text". 0 = passes.
lessons_check() {
  local run=$1 f="$1/lessons.md"
  [ -s "$f" ] || { echo "sv: no lessons.md in $run. A fresh agent writes it: sv.sh prompt $(basename "$run") lessons" >&2; return 1; }
  awk -v ledger="$run/ledger.md" -v pass_re="$STEP_PASS_RE" '
    BEGIN {
      while ((getline l < ledger) > 0) {
        if (match(l, /^[0-9]+[a-z]?\. /)) { id = substr(l, 1, RLENGTH - 2); seen[id] = 1; if (l ~ pass_re) ok[id] = 1 }
        if (l ~ /^([0-9]+[a-z]?\. |LINE )/ && match(l, /retracts [0-9]+[a-z]?/)) retracted[substr(l, RSTART + 9, RLENGTH - 9)] = 1
      }
    }
    function action_check(    a) {
      if ($0 !~ /^L[0-9]+\. Action: ./) { fail("must start \"L<n>. Action: <general imperative>\""); return }
      a = $0; sub(/^L[0-9]+\. Action: /, "", a); sub(/ \|.*/, "", a)
      if (a ~ /[0-9]/) fail("the Action holds a digit; numbers and run-specific names go in the evidence")
    }
    function fail(msg) { printf "sv: lessons.md line %d: %s: %s\n", NR, msg, $0 > "/dev/stderr"; bad = 1 }
    /^No lessons: ./ { none = 1; next }
    /^[ \t]*$/ || /^#/ { next }
    {
      n++
      if ($0 !~ /^L[0-9]+\. /) { fail("a lesson line starts with L<n>."); next }
      action_check()
      if ($0 !~ /applies to:/) fail("no scope (\"applies to: ...\")")
      t = $0; cited = 0
      while (match(t, /[Ss]tep [0-9]+[a-z]?/)) {
        id = substr(t, RSTART + 5, RLENGTH - 5); t = substr(t, RSTART + RLENGTH); cited++
        if (!(id in seen)) fail("step " id " is not in the ledger")
        else if (!(id in ok)) fail("step " id " did not have review PASS")
        else if (id in retracted) fail("step " id " was retracted")
      }
      if (!cited) fail("cites no ledger step (\"step N\")")
    }
    END {
      if (n == 0 && !none) { print "sv: lessons.md has no lesson lines. Write L1. ... or one line \"No lessons: <reason>\"." > "/dev/stderr"; bad = 1 }
      exit bad
    }' "$f"
}

# Refuse closing a run that took steps without lessons that pass. A run with no steps has nothing to teach.
lessons_required() {
  has_steps "$1" || return 0
  lessons_check "$1" || die "next done refused: $1/lessons.md must pass 'sv.sh lessons check $(basename "$1")' first"
}

cmd_lessons() {
  [ "${1:-}" = check ] && [ $# -eq 2 ] || die "usage: sv.sh lessons check <slug>"
  local run; run=$(run_dir "$2")
  lessons_check "$run" && echo "lessons: ok"
}

# carried.md: Critical lines carry "| Fits: \"<brief quote>\"" (checked against brief.md); "L<n>. requirement | from: run step N | why: ..." lines, or one "None apply: <reason>" line.
carried_check() {
  local f="$1/carried.md"
  [ -s "$f" ] || { echo "sv: no carried.md in $1. Run sv.sh carry $(basename "$1"), spawn the carry agent on the prompt it prints, then retry." >&2; return 1; }
  local map rc; map=$(mktemp); carry_source_map > "$map"
  awk -v brief="$1/brief.md" -v map="$map" '
    function squash(x) { gsub(/[ \t]+/, " ", x); return x }
    function fail(msg) { printf "sv: carried.md line %d: %s: %s\n", NR, msg, $0 > "/dev/stderr"; bad = 1 }
    # The Action of line <id> in a source lessons.md (empty when there is no such line); the file is read once.
    function source_action(key, id,    path, l, x) {
      path = srcpath[key]
      if (!(path in loaded)) { loaded[path] = 1
        while ((getline l < path) > 0) if (match(l, /^L[0-9]+\. Action: ./)) { x = l; sub(/^L[0-9]+\. Action: /, "", x); sub(/ \|.*/, "", x); act[path, substr(l, 1, index(l, ".") - 1)] = x } }
      return ((path, id) in act) ? act[path, id] : ""
    }
    BEGIN {
      while ((getline l < map) > 0) { split(l, mp, "\t"); srcpath[mp[1]] = mp[2] }
      # the target brief without its own "## Carried requirements" section (a quote of the slot would fit itself)
      while ((getline l < brief) > 0) {
        if (l ~ /^## /) skip = (l ~ /^## Carried requirements[ \t]*$/)
        if (!skip) text = text " " squash(l)
      }
    }
    /^[ \t]*$/ { next }
    /^## Critical[ \t]*$/ { crit++; tier = "crit"; next }
    /^## Background[ \t]*$/ { back++; tier = "back"; next }
    /^#/ { next }
    /^None apply: ./ { none++; next }
    /^L[0-9]+\. / { n++
      if (tier == "crit") {
        if ($0 !~ /^L[0-9]+\. Action: ./) fail("a Critical line starts \"L<n>. Action: <general imperative>\"")
        else { a = $0; sub(/^L[0-9]+\. Action: /, "", a); sub(/ \|.*/, "", a); if (a ~ /[0-9]/) fail("the Action holds a digit; numbers and run-specific names go in the Evidence field")
          fr = ""; if (match($0, /\| from: [^|]*/)) fr = substr($0, RSTART + 8, RLENGTH - 8)
          if (!match(fr, /[A-Za-z0-9._-]+\/[A-Za-z0-9._-]+ L[0-9]+/)) fail("a Critical line copies a source lesson: \"| from: <repo>/<slug> L<m>\", the line of that run'"'"'s lessons.md whose Action it copies; a lesson with no source line goes under Background")
          else { split(substr(fr, RSTART, RLENGTH), sp, " "); sa = ""
            if (!(sp[1] in srcpath)) fail("no lessons.md for " sp[1] " (a Critical line copies the Action of a line in a source run'"'"'s lessons.md)")
            else if ((sa = source_action(sp[1], sp[2])) == "") fail(sp[1] " has no " sp[2] " line with an Action in its lessons.md")
            else if (sa != a) fail("the Action is not byte-equal to the Action of " sp[1] " " sp[2] " (" substr(sa, 1, 60) "); copy it, do not reword it") } }
        if ($0 !~ /\| Evidence: [^|]*[Ss]tep/) fail("a Critical line needs \"| Evidence: step N, <numbers, spread>\"")
        if (!match($0, /\| First move: [^|]*[^ |]/)) fail("a Critical line needs | First move: <one concrete action for steps 1-5 of the target run, in the terms of the target brief, quoting the brief clause it serves between double quotes>")
        else { fm = substr($0, RSTART + 14, RLENGTH - 14)
          if (!match(fm, /"[^"]*"/)) fail("the First move quotes no brief clause (put the clause it serves between double quotes)")
          else { fq = squash(substr(fm, RSTART + 1, RLENGTH - 2))
            if (length(fq) < 8) fail("the First move quote is too short (8 characters at least)")
            else if (index(text, fq) == 0) fail("the First move quote is not in the target brief (" brief "); quote the brief verbatim") } }
        if (!match($0, /\| Fits: "[^"|]*"/)) fail("a Critical line needs | Fits: \"<verbatim quote from the target brief>\", the part of the brief it changes; a line with no fitting quote goes under Background")
        else { q = substr($0, RSTART + 9, RLENGTH - 10); q = squash(q)
          if (length(q) < 8) fail("the Fits quote is too short (8 characters at least)")
          else if (index(text, q) == 0) fail("the Fits quote is not in the target brief (" brief "); quote it verbatim, or move the line to Background") }
      }
      if (tier != "crit" && $0 !~ /\| from: [^|]*([Ss]teps? [0-9]+|CARD [0-9]+)/) fail("no source (\"| from: <repo>/<slug> step N\", \"steps 6, 7\", \"steps 1-2\" or \"CARD N\")")
      if ($0 !~ /\| why: ./) fail("no reason (\"| why: ...\")")
      next }
    { fail("a carried line is L<n>. ... or \"None apply: <reason>\"") }
    END { if (n + none == 0) { print "sv: carried.md is empty. Write L<n>. lines or \"None apply: <reason>\"." > "/dev/stderr"; bad = 1 }
          if (n && none) { print "sv: carried.md mixes lessons and \"None apply\"." > "/dev/stderr"; bad = 1 }
          if (n && !(crit && back)) { print "sv: carried.md needs tier headers \"## Critical\" and \"## Background\" (a lesson goes under one of them)." > "/dev/stderr"; bad = 1 }
          exit bad }' "$f"
  rc=$?; rm -f "$map"; return $rc
}

# The source lessons files carry can copy from: "repo/slug<TAB>path" for every run with a lessons.md under the carry roots.
carry_source_map() {
  local root d repo
  while IFS= read -r root; do
    [ -d "$root/.supervisor/runs" ] || continue
    repo=$(basename "$(cd "$root" && pwd)")
    for d in "$root"/.supervisor/runs/*/; do [ -s "$d/lessons.md" ] && printf '%s/%s\t%s\n' "$repo" "$(basename "$d")" "$d""lessons.md"; done
  done < <(carry_roots)
}

# A brief with a "## Carried requirements" slot opts in: its first proposal waits for carried.md.
# Older briefs, and runs that already have ledger steps, are grandfathered.
carry_required() {
  local run=$1
  grep -qx '## Carried requirements' "$run/brief.md" 2>/dev/null || return 0
  has_steps "$run" && return 0
  carried_check "$run" || die "the first proposal waits for carried.md (a fresh agent, never the opener, writes it)"
}

# Open carried items: ids in carried.md not closed by a PASS step line "applies L<n>" or a "CARD ...: drop L<n>" line.
open_items() {
  local run=$1
  [ -s "$run/carried.md" ] || return 0
  awk -v pass_re="$STEP_PASS_RE" '
    function ids(s, kw,    m, chunk, t) {
      while (match(s, "(" kw ") L[0-9]+((, ?| and )L[0-9]+)*")) {
        chunk = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        while (match(chunk, /L[0-9]+/)) { closed[substr(chunk, RSTART, RLENGTH)] = 1; chunk = substr(chunk, RSTART + RLENGTH) }
      }
    }
    NR == FNR { if (match($0, /^L[0-9]+\./)) order[++n] = substr($0, 1, RLENGTH - 1); next }
    /^[0-9]+[a-z]?\. / && $0 ~ pass_re { ids($0, "applies") }
    /^CARD/ { ids($0, "drop") }
    END { for (i = 1; i <= n; i++) if (!(order[i] in closed)) print order[i] }' "$run/carried.md" "$run/ledger.md"
}

# Critical open items: ids under "## Critical" in carried.md not closed by a PASS "applies L<n>" or a "drop L<n>" card.
open_critical() {
  local run=$1 crit
  [ -s "$run/carried.md" ] || return 0
  crit=$(awk '/^## Critical[ \t]*$/ { on = 1; next } /^#/ { on = 0 } on && match($0, /^L[0-9]+\./) { print substr($0, 1, RLENGTH - 1) }' "$run/carried.md")
  [ -n "$crit" ] || return 0
  open_items "$run" | grep -Fxf <(printf '%s\n' "$crit") || true
}

# The brief's "## Apply-by" field: a Critical item is applied by this step number at the latest. Default 5.
apply_by() {
  local n; n=$(brief_field "$1" "Apply-by" | grep -oE '[0-9]+' | head -n1)
  echo "${n:-5}"
}

# Critical open items past their window: steps done >= Apply-by and still open.
overdue_items() {
  local run=$1 done_n
  done_n=$(grep -cE '^[0-9]+[a-z]?\. ' "$run/ledger.md" 2>/dev/null || true)
  [ "${done_n:-0}" -ge "$(apply_by "$run")" ] && open_critical "$run"
  return 0
}

# carry due: every open Critical item has, in the proposal's Carried block, one entry:
#   "L<n> applied: "<verbatim quote from this proposal>""   (the quote, 12+ chars, must occur in the proposal body outside the Carried block)
#   "L<n> by step <k>: <check>"                                (k <= Apply-by)
# A bare "not applicable", a missing entry, an "applied" with no quote or a quote that is not in the body, a plan with no check,
# or k past the window is refused. An OVERDUE item can only be "applied". The Carried block is the "Carried:" line plus the
# lines right after it, up to a blank line or heading. 0 = passes. Whether a quote really applies the lesson is the
# gate's job, not this check's.
carried_due() {
  local run=$1 prop=$2 ids over by
  [ -f "$prop" ] || { echo "sv: no proposal at $prop" >&2; return 1; }
  ids=$(open_critical "$run" | paste -sd' ' -)
  [ -n "$ids" ] || return 0
  over=$(overdue_items "$run" | paste -sd' ' -); by=$(apply_by "$run")
  awk -v ids="$ids" -v over="$over" -v by="$by" -v cf="$run/carried.md" '
    function norm(x) { x = tolower(x); gsub(/[*_`"]/, "", x); gsub(/[ \t\r\n]+/, " ", x); return x }
    BEGIN { n = split(ids, want, " "); m = split(over, ov, " "); for (i = 1; i <= m; i++) late[ov[i]] = 1 }
    /^[ \t>*_-]*Carried:/ { inblk = 1; txt = txt " " $0; next }
    inblk && (/^[ \t]*$/ || /^#/) { inblk = 0 }
    inblk { txt = txt " " $0; next }
    { body = body " " $0 }
    END {
      body = norm(body)
      # split the Carried text into per-item segments at each L<n> token; ids with an empty segment share the next one
      t = txt; pend = ""
      while (match(t, /L[0-9]+/)) {
        id = substr(t, RSTART, RLENGTH); rest = substr(t, RSTART + RLENGTH)
        seg = rest; if (match(rest, /L[0-9]+/)) seg = substr(rest, 1, RSTART - 1)
        pend = pend " " id
        probe = seg; gsub(/[ ,.;:&]+|and|\*/, "", probe)
        if (probe != "") { k = split(pend, p, " "); for (j = 1; j <= k; j++) segof[p[j]] = seg; pend = "" }
        t = rest
      }
      for (i = 1; i <= n; i++) {
        id = want[i]; sg = segof[id]
        if (!(id in segof)) { printf "sv: carry due: %s is a Critical open item and the proposal has no `Carried:` entry for it\n", id > "/dev/stderr"; bad = 1; continue }
        pos = sg; gsub(/not (yet )?(applied|applicable)|does not apply|do not apply|don.t apply/, "", pos)
        if (match(sg, /by step [0-9]+/)) {
          k = substr(sg, RSTART + 8, RLENGTH - 8) + 0; after = substr(sg, RSTART + RLENGTH)
          if (id in late) { printf "sv: carry due: %s is OVERDUE (window was step %d); the proposal must apply it, not plan it\n", id, by > "/dev/stderr"; bad = 1 }
          else if (k > by) { printf "sv: carry due: %s planned for step %d, past the Apply-by window (step %d)\n", id, k, by > "/dev/stderr"; bad = 1 }
          else { c = after; gsub(/^[ :,.;-]+/, "", c); if (length(c) < 4) { printf "sv: carry due: %s planned by step %d with no check (\"by step %d: <check>\")\n", id, k, k > "/dev/stderr"; bad = 1 } }
        } else if (pos ~ /(^|[^a-z])(applied|applies|applying)/) {
          q = ""
          if (match(sg, /"[^"]+"/) || match(sg, /`[^`]+`/)) q = substr(sg, RSTART + 1, RLENGTH - 2)
          nq = norm(q)
          if (length(nq) < 12) { printf "sv: carry due: %s is claimed applied with no quote; write: %s applied: \"<verbatim text from this proposal that does it>\"\n", id, id > "/dev/stderr"; bad = 1 }
          else if (index(body, nq) == 0) { printf "sv: carry due: %s is claimed applied but the quote is not in the proposal body: %s\n", id, substr(q, 1, 80) > "/dev/stderr"; bad = 1 }
        }
        else { printf "sv: carry due: %s needs applied: \"<quote from this proposal>\" or \"by step <k>: <check>\" (k <= %d), not a deferral or a bare \"not applicable\"\n", id, by > "/dev/stderr"; bad = 1 }
      }
      exit bad
    }' "$prop"
}

# Put carried.md into the brief's "## Carried requirements" slot (replacing what is there).
carried_fill() {
  local run=$1 tmp="$1/brief.md.tmp"
  carried_check "$run" || return 1
  awk -v cf="$run/carried.md" '
    function slot(   l) { print "## Carried requirements"; print ""
      while ((getline l < cf) > 0) { if (l ~ /^## (Critical|Background)[ \t]*$/) print "#" l; else if (l !~ /^[ \t]*$/ && l !~ /^#/) print l }
      print ""; done = 1 }
    $0 == "## Carried requirements" { slot(); skip = 1; next }
    /^## / { skip = 0 }
    !skip { print }
    END { if (!done) { print ""; slot() } }' "$run/brief.md" > "$tmp" && mv "$tmp" "$run/brief.md"
}

carry_roots() { echo .; local IFS=:; local r; for r in ${SV_CARRY_ROOTS:-}; do [ -n "$r" ] && echo "$r"; done; }

# Every human answer in a decisions.md, verbatim, each with its file:line: "### Human answer" blocks,
# "Answer (Alan...)" paragraphs, and "## CARD ... (Alan ..." sections (first 40 lines each).
human_answers() {
  awk -v f="$1" '
    function flush() { if (on) print ""; on = 0 }
    /^## / { flush() }
    /^### / && $0 !~ /^### Human answer/ { flush() }
    /^## CARD.*\(Alan/ || /^### Human answer/ { on = 1; cnt = 0; printf "[%s:%d]\n", f, NR }
    /Answer \(Alan/ && !on { on = 2; cnt = 0; printf "[%s:%d]\n", f, NR }
    on && NF { if (++cnt <= 40) print; next }
    on == 2 && !NF { flush() }
    END { flush() }' "$1"
}

# The runs the brief's "## Builds on" section names, as "repo/slug" tokens (one line of output). "none" or empty names nothing.
builds_on() {
  awk '$0 == "## Builds on" { on = 1; next } /^## / { on = 0 } on { gsub(/[`,*]/, " "); sub(/^[ \t]*-/, ""); for (i = 1; i <= NF; i++) if ($i ~ /^[A-Za-z0-9._-]+\/[A-Za-z0-9._-]+$/) printf "%s ", $i }' "$1/brief.md" 2>/dev/null
}

# The carry agent's input: the target brief, and for each run whose brief names the target the paths to its
# ledger, decisions and lessons, plus every human answer inline.
carry_prompt() {
  local slug=$1 run=$2 file="$2/.prompts/carry.md"
  mkdir -p "$run/.prompts"
  local own; own=$(cd "$run" && pwd)
  local target; target=$(brief_field "$run" "Target")
  local terms; terms=${target:-$(echo "$slug" | tr '_-' '  ')}
  {
    echo "# Carry · $slug"
    section "Target brief"; cat "$run/brief.md"
    section "Source runs (this repo's earlier runs whose brief names this run's target: $terms; plus runs the brief's Builds on field names)"
    echo "Read each run's ledger, decisions and lessons yourself; the human's answers are inline below."
    local root d abs repo m=0 t hit named; named=$(builds_on "$run")
    while IFS= read -r root; do
      [ -d "$root/.supervisor/runs" ] || continue
      repo=$(basename "$(cd "$root" && pwd)")
      for d in "$root"/.supervisor/runs/*/; do
        abs=$(cd "$d" && pwd)
        [ "$abs" = "$own" ] && continue
        [ -s "$d/brief.md" ] || continue
        hit=0
        if [ "$root" = . ]; then
          for t in $terms; do [ "${#t}" -ge 4 ] && grep -qiF -- "$t" "$d/brief.md" && hit=1; done
        fi
        case " $named " in *" $repo/$(basename "$abs") "*) hit=1 ;; esac
        [ "$hit" -eq 1 ] || continue
        m=$((m + 1))
        echo; echo "### $repo/$(basename "$abs"): $(awk '$0 == "## Goal" { on = 1; next } on && NF { print substr($0, 1, 160); exit }' "$d/brief.md")"
        echo "- brief: $d""brief.md"
        [ -s "$d/ledger.md" ] && echo "- ledger: $d""ledger.md"
        [ -s "$d/decisions.md" ] && echo "- decisions: $d""decisions.md"
        [ -s "$d/lessons.md" ] && echo "- lessons: $d""lessons.md"
        grep -qE '^[0-9]+[a-z]?\. ' "$d/ledger.md" 2>/dev/null && [ ! -s "$d/decisions.md" ] &&
          echo "- UNJUDGED: this run has ledger steps but no decisions.md, so no gate, reviewer or skeptic ever ran. Its results are the worker's own claims: nothing from it is Critical, and anything this run builds on from it must be checked by the skeptic first."
        if [ -s "$d/decisions.md" ]; then
          echo; echo "#### Human answers in $repo/$(basename "$abs")"; echo
          human_answers "$d""decisions.md"
        fi
      done
    done < <(carry_roots)
    [ "$m" -eq 0 ] && echo "(none)"
    section "Your task"
    cat <<EOF
You are the carry agent: a fresh agent that did not open this run. Decide which earlier lessons bind this run, so the human does not have to re-teach them.
Work from the source records, not only from the lessons files: read each source run's ledger.md and decisions.md (the human's answers above are the strongest evidence), then lessons.md.
Sort every line into two tiers, no cap:
- Critical: a competent agent starting this run without it would likely lose many steps finding it out, or the human already had to force it. Established results on method, architecture, training recipe, data, environment variation, and law-level or mechanism reads, including negative results, each change what this run builds or tests even when the brief does not mention the topic. A result that held in a related setup is Critical only when it fits this brief (next paragraph).
- Background: still true and relevant, less costly to miss.
A line from an UNJUDGED source run is never Critical.
A line that conflicts with a rule of this brief (frozen models, a measured race the brief requires, matched budgets or matched arms) is not Critical: it goes to Background or out. Critical means the line changes something this brief actually says, and you can quote it.
Leave out ops tips (launchers, job names, cost meters, bucket checkers, logging, library versions), single-setup details and generic advice. If two lines say the same thing, keep the one with the stronger evidence.
Write \`$run/carried.md\` with two headers, \`## Critical\` then \`## Background\`, and under them one line per lesson, best first:
\`L<n>. <do X / don't Y / check Z first> | from: <repo>/<slug> step <N> | why: <why it applies to this run>\`
A Critical line copies a lesson that a source run already wrote: its Action is the Action of one line of that run's lessons.md, copied byte for byte (never reworded, shortened or merged), and it cites that line as "from: <repo>/<slug> L<m>". sv.sh refuses a Critical line whose Action differs by one byte from the cited line. A lesson that has no line in any source lessons.md (for example one only the human's card answers state) goes under Background, worded as you like. A Critical line is a general action plus its evidence, so the proposer reads an instruction, not a story about the source run:
\`L<n>. Action: <one general imperative: what to do or not do, in terms of any run of this kind; no digits, no run-specific names or numbers> | Evidence: step <N>, <the numbers with their spread, what was measured> | Fits: "<a verbatim quote from the target brief above: the sentence or requirement this line changes>" | First move: <one concrete action for this run's steps 1-5, in this brief's own terms, ending with the brief clause it serves in double quotes> | from: <repo>/<slug> L<m> | why: <why it applies to this run>\`
The Action is copied; Evidence (from that source line, with numbers), Fits, First move and why are yours.
The First move is the Action restated for this target: what the proposer does in step 1 to 5 of this run, named with the brief's own words (its models, data, goal, metric), with the clause it serves quoted verbatim from the target brief. It may hold digits and the brief's names. It uses only what the source records and this brief say: no fact about this run that is not in them. A First move you cannot write from the brief and the source records means the line is Background.
Everything specific (numbers, task names, run names) goes after "Evidence:", never into the Action. sv.sh refuses a Critical line with no Action, no Evidence, no First move (or one with no verbatim brief quote), a digit in the Action, or a Fits quote that is missing or not found verbatim in the target brief (outside the Carried requirements section). A line you cannot quote the brief for goes under Background.
The source runs above are this repo's own earlier runs and the runs this brief's Builds on field names. Another repo's run is not a source unless the brief names it.
Number L1, L2, ... through the whole file. Every Background line cites its source after "from:" as <repo>/<slug> followed by one of: "step N", "steps N, M", "steps N-M", or "CARD N" (you may combine, e.g. "steps 6, 7 and CARD 21"). Nothing else in the file.
If none apply, write the single line \`None apply: <reason>\`. Stating it is required.
Then reply with only: \`DONE: $run/carried.md\`
Do not call memory or recall tools (team-memory or similar). Everything you need is above or in the repo.
EOF
  } > "$file"
  echo "$file"
}

cmd_carry() {
  local slug=${1:-}; [ -n "$slug" ] || die "usage: sv.sh carry <slug> [check|open|fill]"
  local run; run=$(run_dir "$slug")
  case "${2:-}" in
    "")    carry_prompt "$slug" "$run" ;;
    check) carried_check "$run" && echo "carried: ok" ;;
    open)  open_items "$run" ;;
    fill)  carried_fill "$run" && echo "carried: brief slot filled" ;;
    due)   [ -n "${3:-}" ] || die "usage: sv.sh carry <slug> due <proposal>"
           carried_due "$run" "$3" && echo "carried: due ok" ;;
    *)     die "usage: sv.sh carry <slug> [check|open|fill|due <proposal>]" ;;
  esac
}

# What the propose, gate and diagnostician prompts say about carried requirements.
carried_block() {
  local run=$1 role=$2 open
  [ -s "$run/carried.md" ] || return 0
  section "Carried requirements"
  grep -v '^[[:space:]]*$' "$run/carried.md"
  grep -q '^L[0-9]' "$run/carried.md" || return 0
  open=$(open_critical "$run" | paste -sd, - | sed 's/,/, /g')
  local over by; over=$(overdue_items "$run" | paste -sd, - | sed 's/,/, /g'); by=$(apply_by "$run")
  echo
  echo "Open (not yet applied or dropped): ${open:-none}. Only the Critical tier is open; Background is reference, no \`Carried:\` entry needed."
  [ -n "$over" ] && echo "OVERDUE (past the Apply-by window, step $by): $over."
  case "$role" in
    propose)
      echo "Each Critical item carries a \`First move\`: the concrete action for steps 1-5 of this run. Applying an item means doing its First move (or an equal action) in the proposal."
      echo "Each open Critical item is applied by this proposal, or the proposal dates it, one line per item, in a \`Carried:\` block: \`L1 applied: \"<a verbatim quote from this proposal that does it>\"\` or \`L2 by step <k>: <check that will show it>\` with k no later than step $by. An applied quote that is not in the proposal body is refused. A bare \"not applicable\", \"not yet\" or a step past $by is refused by \`sv.sh carry <slug> due <proposal>\`. The step is logged with \`applies L<n>\` when it applies one."
      [ -n "$over" ] && echo "An OVERDUE item cannot be planned again: this proposal must apply it ($over)." ;;
    gate)
      echo "End your output with one line \`Carried: L1 honoured, L3 ignored, ...\` covering every open item. An applicable item the proposal ignores without a stated reason is a REDIRECT. For each \`applied: \"<quote>\"\` claim, read the quote in the proposal body and check it does what the lesson says; a quote that only mentions the lesson, or a quoted plan for later, is a REDIRECT. sv.sh only checks that the quote exists."
      [ -n "$over" ] && echo "OVERDUE items ($over): the gate must REDIRECT unless the proposal applies each one now." ;;
    diagnostician) echo "Treat the open items as first suspects: check whether the stuck pattern is something an open item already says." ;;
  esac
}

cmd_principles() {
  local run; run=$(run_dir "$1"); shift
  local out="$run/principles.merged.md" work="$run/work.merged.md" kind f
  : > "$out"; : > "$work"
  for kind in "$@"; do
    for f in "$SKILL_DIR/principles/$kind.md" "$HOME/.claude/supervisor/principles/$kind.md"; do
      [ -f "$f" ] && { cat "$f"; echo; } >> "$out"
    done
    # How a worker goes about this kind of work (the loop inside one step), read by workers only.
    for f in "$SKILL_DIR/principles/$kind.work.md" "$HOME/.claude/supervisor/principles/$kind.work.md"; do
      [ -f "$f" ] && { cat "$f"; echo; } >> "$work"
    done
  done
  [ -f .supervisor/principles.md ] && cat .supervisor/principles.md >> "$out"
  local size; size=$(wc -c < "$out")
  [ "$size" -gt "$PRINCIPLES_WARN_BYTES" ] &&
    echo "sv: warning: merged principles are $size bytes; every judge reads them each step. Offer the human a pruning card." >&2
  echo "$out"
}

look_back_block() {
  local sv="$SKILL_DIR/scripts/sv.sh"
  section "Look back"
  cat <<EOF
Past runs, in this repo and others on this machine, are searchable. Fetch only what you need, when you need it.
- \`bash $sv atlas search '<terms>' [--repo R] [--limit N]\`: cited rows, one line each, capped.
- \`bash $sv atlas run <slug>\`: every stored row of one run.
Use it before proposing, when judging a lever that may repeat an earlier one, and at a diagnosis.
Cite what you used as \`repo/slug step file:line\`. Keep only the rows you need.
EOF
}

judge_footer() {
  local run=$1 heading=$2 reply=$3
  cat <<EOF

## Where your output goes

Append your full output to \`$run/decisions.md\` in one shell append (\`cat >> $run/decisions.md <<'EOF_OUT'\`), starting with this exact heading line:

$heading

Then reply with only: $reply
Results only: no restating the inputs, no preamble, no recap of what you read. Your full output is at most 250 words (a diagnosis at most 400).
Your reply goes to a router that reads nothing past it. Anything more is wasted tokens.
Do not call memory or recall tools (team-memory or similar); the atlas search in Look back is the one allowed look-back. Everything else you need is above or in the repo.
EOF
}

worker_footer() {
  local role=$1 run=$2 step=$3 out=$4
  echo
  echo "## Your task"
  echo
  case "$role" in
    propose) cat <<EOF
Propose the next step. Do not execute anything.
Write the proposal to \`$out\`, **at most 300 words**, with these fields:
- **Step:** what to do, concretely.
- **Brief question:** which question in the brief it answers.
- **Path item or metric:** which path-to-success item or success-metric reading it brings closer.
- **Decision value:** which result would change the next move, and how.
- **Cost:** compute/spend estimate and wall time.
If the latest diagnosis names a direction, follow its direction 1.
Reply with only the proposal's path and a one-line summary.
EOF
    ;;
    execute) cat <<EOF
Carry out the approved proposal above. Put every output under \`$out/\`.
Write \`$out/summary.md\`, **at most 200 words**: what ran, where each result file is, and the key numbers copied from those files.

Long jobs: if anything will run longer than about 5 minutes, launch it detached, record run IDs and where results will land in the summary, and stop. Do not wait and do not poll logs. Reply with:
\`WAIT: <one shell command that blocks until the job has finished, exits when it does, and prints at most a few lines>\`
Otherwise reply with: \`DONE: $out/summary.md\`
Never print more than 20 lines of a log at once.
EOF
    ;;
    collect) cat <<EOF
The long job for this step has finished (the wait output is above). Gather its results into \`$out/\`, check they are complete, and update \`$out/summary.md\` (at most 200 words, numbers copied from files).
If it failed, say so in the summary with the error lines. Do not relaunch it.
Reply with: \`DONE: $out/summary.md\`
Never print more than 20 lines of a log at once.
EOF
    ;;
  esac
  echo
  echo "Token budget: results only. Read only the files the task needs and grep or head before reading whole files. Write numbers and tables, not narration. Your reply is the single line asked for above, nothing else: details belong in the files, and a longer reply is wasted tokens read by a router that ignores it."
  echo "Do not call memory or recall tools (team-memory or similar); the atlas search in Look back is the one allowed look-back. Everything else you need is above or in the repo."
}

lessons_review_block() {
  section "Judging lessons.md"
  cat <<EOF
This output is a lessons file. Mechanical checks (cited steps exist, have review PASS, not retracted) are run by sv.sh:
$(lessons_check "$1" 2>&1 && echo "- sv.sh lessons check: ok")
Judge what the script cannot: open the cited step's files and confirm each lesson says what they show, with the number and spread. REWORK for a lesson that is unsupported, generic (a competent agent would do it anyway), or scoped wider than its evidence.
EOF
}

lessons_footer() {
  local run=$1 out=$2
  cat <<EOF

## Your task

You are the lessons agent: a fresh agent that did not run these steps. Write \`$out\`, the run's established results for the next run that builds on it.
- One line per lesson, best first (most useful to a later run on another task first): \`L<n>. Action: <general imperative: do X / don't Y / check Z first, no digits and no run-specific names> | applies to: <scope, with the condition> | evidence: step <N>, <the number with its spread> [, step <M>]\`. Numbers, task and run names go after "evidence:", never in the Action; sv.sh refuses an Action with a digit
- Cite only ledger steps with \`review: PASS\` that no later line retracts. A line that cites no step is refused by \`sv.sh lessons check\`.
- Open the cited step's files (\`$run/outputs/step-NN/\`, \`decisions.md\`) and copy numbers from them. Negative results are allowed, scoped and labelled (for example: "X did not help on <task>, 3 seeds").
- Rank for transfer: put first the lessons a run on a different task would still need. Write one line per established result that has a goal-level effect: the method or architecture that worked or was kept (and what it was kept over), what was learnt about the data, the environment or its variations, which laws or behaviours the model was read to have learned or not, including negative results. Scope each line to the result it rests on. Ops tips (cost meters, checkpoint loading, bucket retries) go last.
- Skip generic advice. A lesson must change what a competent agent would otherwise do.
- If nothing was established, write the single line \`No lessons: <reason>\`.
Run \`bash $SKILL_DIR/scripts/sv.sh lessons check $(basename "$run")\` and fix every line it prints.
Reply with only: \`DONE: $out\`
Do not call memory or recall tools (team-memory or similar). Everything you need is above or in the repo.
EOF
}

cmd_prompt() {
  local slug=$1 role=$2; shift 2
  local run; run=$(run_dir "$slug")
  local item="" feedback=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --feedback-stdin) feedback=$(cat) ;;
      *) item=$1 ;;
    esac
    shift
  done
  case "$role" in
    propose|gate|execute|collect)
      { [ -e "$run/drift.pending" ] || [ -e "$run/claim.pending" ]; } && die "$(stop_message "$run")" ;;
  esac
  case "$role" in propose|gate) belief_ready "$run" || exit 1 ;; esac
  [ "$role" = propose ] && { carry_required "$run" || exit 1; }
  [ "$role" = gate ] && [ -n "$item" ] && { carried_due "$run" "$item" || die "the gate waits for a proposal that applies or dates every open Critical carried item (sv.sh carry $slug due)"; }
  local step; step=$(next_step "$run")
  mkdir -p "$run/.prompts" "$run/proposals" "$run/outputs"

  local brief_size; brief_size=$(wc -c < "$run/brief.md")
  [ "$brief_size" -gt "$BRIEF_WARN_BYTES" ] &&
    echo "sv: warning: brief.md is $brief_size bytes; every judge and worker reads it each step. Offer the human a trimming card." >&2

  local out="" n=1
  case "$role" in
    propose)
      out="$run/proposals/step-$(printf %02d "$step").md"
      while [ -e "$out" ]; do n=$((n + 1)); out="$run/proposals/step-$(printf %02d "$step")-v$n.md"; done ;;
    execute|collect) out="$run/outputs/step-$(printf %02d "$step")" ;;
    lessons) out="$run/lessons.md" ;;
    gate|reviewer|diagnostician) ;;
    skeptic) [ -n "$item" ] || die "usage: sv.sh prompt <slug> skeptic <summary.md|audit>" ;;
    *) die "unknown role: $role" ;;
  esac

  local file="$run/.prompts/step-$(printf %02d "$step")-$role.md"
  n=1; while [ -e "$file" ]; do n=$((n + 1)); file="$run/.prompts/step-$(printf %02d "$step")-$role-$n.md"; done

  {
    echo "# Step $step · $role"
    section "Brief"; cat "$run/brief.md"
    case "$role" in
      gate|reviewer|diagnostician|skeptic)
        section "Principles"; cat "$run/principles.merged.md" 2>/dev/null ;;
    esac
    # An audit starts from the brief and the system as it is, not from the ledger's story.
    if [ "$role" != skeptic ] || [ "$item" != audit ]; then
      section "Ledger"; cat "$run/ledger.md" 2>/dev/null
    fi
    case "$role" in
      propose|gate|diagnostician) carried_block "$run" "$role" ;;
    esac
    case "$role" in
      propose|execute|collect)
        [ -s "$run/work.merged.md" ] && { section "How to work"; cat "$run/work.merged.md"; }
        local diag; diag=$(latest_diagnosis "$run")
        [ -n "$diag" ] && { section "Latest diagnosis"; printf '%s\n' "$diag"; } ;;
    esac
    case "$role" in
      gate)     section "Proposal"; cat "$item" ;;
      execute)  section "Approved proposal"; cat "$item" ;;
      skeptic)  if [ "$item" = audit ]; then
                  section "Audit target"
                  echo "The whole system as it stands now, in this repo ($(pwd)). The ledger is left out on purpose: work out what the system actually does from the code, configs, data and eval records, and hold it to the brief's Claim and Upset to learn."
                  echo "Step outputs so far, if you need numbers: \`$run/outputs/\`."
                else
                  section "Outputs"; echo "Output directory: \`$(dirname "$item")/\`"; echo; echo "Worker's summary (a lead, not evidence):"; echo; cat "$item"
                fi ;;
      reviewer) section "Outputs"; echo "Output directory: \`$(dirname "$item")/\`"; echo; echo "Worker's summary:"; echo; cat "$item"
                [ "$(basename "$item")" = lessons.md ] && lessons_review_block "$run" ;;
      collect)  section "Launch summary"; cat "$item"
                section "Wait output (last 30 lines)"; tail -n 30 "$run/wait.log" 2>/dev/null ;;
    esac
    [ -n "$feedback" ] && { section "Feedback to address"; printf '%s\n' "$feedback"; }
    look_back_block
    case "$role" in
      gate)          judge_footer "$run" "$(decision_heading "$run" "$step" gate)" "your Verdict line." ;;
      reviewer)      judge_footer "$run" "$(decision_heading "$run" "$step" reviewer)" "your Goal moved line and your Verdict line." ;;
      diagnostician) judge_footer "$run" "$(decision_heading "$run" "$step" diagnostician)" "the three lines of section 1 and your Verdict line." ;;
      skeptic)       local sk=skeptic; [ "$item" = audit ] && sk=audit
                     judge_footer "$run" "$(decision_heading "$run" "$step" "$sk")" "your Claim as it stands line and your Verdict line." ;;
      lessons)       lessons_footer "$run" "$out" ;;
      *)             worker_footer "$role" "$run" "$step" "$out" ;;
    esac
  } > "$file"
  echo "$file"
}

cmd_ledger() {
  local run; run=$(run_dir "$1"); local line=$2 cap=$STEP_CAP counter=""
  case "$line" in *$'\n'*) die "ledger entries are one line" ;; esac
  case "$line" in DIAGNOSIS:*|CARD*|LINE\ *|AUDIT:*) cap=$NOTE_CAP ;; esac

  if [[ "$line" == CARD* ]] && human_stop_open "$run" && [ ! -s "$run/answer.md" ]; then
    die "a drift or claim card is answered by the human only, and $run/answer.md is empty. No standing instruction, night protocol or self-answer covers it. Leave next at card and end the chunk."
  fi
  case "$line" in *SELF-ANSWERED*|*self-answered*)
    die "no ledger entry is self-answered. A choice that changes how the result is reached, the bar or the claim is the human's: card it. Anything else is a gated step." ;;
  esac

  local claim_stop=""
  if [[ "$line" == AUDIT:* ]]; then
    [[ "$line" =~ ^AUDIT:\ (HOLDS|BROKEN|UNTESTED)\ —\ .+ ]] ||
      die "audit entries read 'AUDIT: HOLDS|BROKEN|UNTESTED — <the skeptic's claim as it stands>', copied from the skeptic."
    [ "${BASH_REMATCH[1]}" = HOLDS ] || claim_stop=1
  fi
  if [[ "$line" =~ ^[0-9]+[a-z]?\.\  ]]; then
    local sk=""; [[ "$line" =~ \|\ skeptic:\ (HOLDS|BROKEN|UNTESTED) ]] && sk=${BASH_REMATCH[1]}
    if [[ "$line" =~ \|\ goal:\ moved ]] && [ "$sk" != HOLDS ] && legacy_brief "$run" && [ -z "$sk" ]; then
      legacy_warn
    elif [[ "$line" =~ \|\ goal:\ moved ]]; then
      [ "$sk" = HOLDS ] ||
        die "a step logged 'goal: moved' needs '| skeptic: HOLDS' before the goal field: run the skeptic on the step (sv.sh prompt <slug> skeptic <summary.md>). If it said BROKEN or UNTESTED, log 'goal: flat' with that verdict."
    fi
    [ -n "$sk" ] && [ "$sk" != HOLDS ] && claim_stop=1
  fi

  if [[ "$line" =~ ^([0-9]+[a-z]?\.\ |LINE\ ) ]]; then
    local goal_re='\| goal: (moved|flat(, retracts [0-9]+[a-z]?)?)( \([0-9]+\))?[[:space:]]*$'
    [[ "$line" =~ $goal_re ]] ||
      die "step and LINE entries end with '| goal: moved', '| goal: flat' or '| goal: flat, retracts <step>', copied from the reviewer. sv.sh adds the counter."
    local goal=${BASH_REMATCH[1]}
    counter=$(drift_counter "$run" "$goal")
    line="${line%| goal:*}| goal: $goal ($counter)"
  fi

  [ "${#line}" -le "$cap" ] || die "ledger line is ${#line} characters, cap is $cap. Shorten it; detail belongs in decisions.md."
  printf '%s\n' "$line" >> "$run/ledger.md"
  ( atlas_record "$run" ) || echo "sv: warning: could not record to the atlas; the ledger line is kept" >&2

  [[ "$line" == CARD* ]] && rm -f "$run/drift.pending" "$run/claim.pending"
  if [ -n "$claim_stop" ]; then
    : > "$run/claim.pending"
    echo "sv: CLAIM STOP: the skeptic says the result is not what the human would believe. Write the claim card to $run/card.md from the skeptic's output, set next to card and end the chunk. Only the human's own answer reopens the run."
  fi
  local limit; limit=$(drift_limit "$run")
  if [ -n "$counter" ] && [ "$counter" -gt 0 ] && [ $((counter % limit)) -eq 0 ]; then
    : > "$run/drift.pending"
    echo "sv: DRIFT STOP: the goal has not moved for $counter steps (drift limit $limit). Run the diagnostician, write the drift card to $run/card.md, set next to card and end the chunk. Only the human's own answer reopens the run."
  fi
  return 0
}

cmd_next() {
  local run; run=$(run_dir "$1")
  [ $# -ge 2 ] || { head -n1 "$run/next" 2>/dev/null; return; }
  case "$2" in
    propose|collect|wait:*|done)
      { [ -e "$run/drift.pending" ] || [ -e "$run/claim.pending" ]; } && die "$(stop_message "$run")" ;;
  esac
  [ "$2" = propose ] && { carry_required "$run" || exit 1; belief_ready "$run" || exit 1; }
  if [ "$2" = done ]; then
    lessons_required "$run"
    has_steps "$run" && ! legacy_brief "$run" && ! final_audit_ok "$run" &&
      die "the final card waits for an audit that HOLDS after the last step: spawn the skeptic on 'sv.sh prompt <slug> skeptic audit', log 'AUDIT: <verdict> — <claim>', and copy its claim line onto the final card."
  fi
  printf '%s\n' "$2" > "$run/next"
  local parent; parent=$(brief_field "$run" "Parent")
  if [ "$2" = done ] && [ -n "$parent" ]; then
    echo "sv: this run is a line of '$parent'. Report it there: sv.sh ledger $parent 'LINE $1: <result, with the number> | goal: moved|flat'"
  fi
  return 0
}

run_fingerprint() { cat "$1/next" "$1/ledger.md" "$1/decisions.md" "$1/card.md" 2>/dev/null | cksum; }

cmd_loop() {
  local slug=$1; shift
  local run; run=$(run_dir "$slug")
  local args=("$@")
  [ ${#args[@]} -eq 0 ] && args=(--model opus --permission-mode auto)
  # Compact early, in the chunk's session and its subagents alike. Set it yourself to override.
  export CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=${CLAUDE_AUTOCOMPACT_PCT_OVERRIDE:-60}
  local resume="Use the supervisor:supervise skill to resume run '$slug' for one chunk."

  while :; do
    local next before
    next=$(head -n1 "$run/next" 2>/dev/null) || die "no $run/next; start the run interactively first"
    before=$(run_fingerprint "$run")
    case "$next" in
      done)
        cat "$run/card.md"; return 0 ;;
      card)
        echo; cat "$run/card.md"; echo
        echo "Your answer (end with an empty line):"
        local answer="" l
        while IFS= read -r l && [ -n "$l" ]; do answer+="$l"$'\n'; done
        [ -n "$answer" ] || { echo "sv: no answer, stopping. Re-run to answer later."; return 0; }
        printf '%s' "$answer" > "$run/answer.md"
        claude -p "$resume The human answered the pending card; the answer is in $run/answer.md." "${args[@]}" || die "chunk failed" ;;
      wait:*)
        local wait_cmd=${next#wait:}
        echo "sv: waiting in the shell: $wait_cmd"
        bash -c "$wait_cmd" > "$run/wait.log" 2>&1
        echo "exit status: $?" >> "$run/wait.log"
        printf 'collect\n' > "$run/next"
        continue ;;
      propose|collect)
        claude -p "$resume" "${args[@]}" || die "chunk failed" ;;
      *)
        die "unknown phase in $run/next: $next" ;;
    esac
    [ "$(run_fingerprint "$run")" != "$before" ] ||
      die "the chunk changed nothing in $run (next is still '$next'); stopping so it doesn't loop"
  done
}

# ---- atlas: cross-repo look-back store -------------------------------------------------------
# One tab-separated row per event in $SV_ATLAS_DIR/rows.tsv (default ~/.claude/supervisor/atlas):
#   ts  repo  slug  step  kind  source(file:line, relative to the run folder)  text
# kind: step | line | diagnosis | card | answer | verdict. Rows are only appended; nothing in a run folder moves.
ATLAS_LIMIT_DEFAULT=20
ATLAS_WIDTH=240
atlas_dir() { echo "${SV_ATLAS_DIR:-$HOME/.claude/supervisor/atlas}"; }
file_ts() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || date +%s; }
date_ts() { date -d "$1" +%s 2>/dev/null || date -j -f %Y-%m-%d "$1" +%s 2>/dev/null || die "bad date '$1', use YYYY-MM-DD"; }

# Print the rows of one run folder on stdout. ATLAS_REC=none|card is the record-time mode: rows get the
# current time, and cards and answers (which are overwritten or deleted) are cited where decisions.md holds
# them, and only when the newest ledger line is a CARD. Unset is the import mode.
atlas_rows_for_run() {
  local dir=$1 abs repo slug f ts now; now=$(date +%s)
  abs=$(cd "$dir" 2>/dev/null && pwd) || return 0
  slug=$(basename "$abs"); repo=$(basename "$(cd "$abs/../../.." && pwd)")
  if [ -s "$abs/ledger.md" ]; then
    ts=$(file_ts "$abs/ledger.md"); [ -n "${ATLAS_REC:-}" ] && ts=$now
    awk -v ts="$ts" -v repo="$repo" -v slug="$slug" 'BEGIN { OFS = "\t"; step = "-" }
      { gsub(/\t/, " ") }
      /^[0-9]+[a-z]?\. / { split($0, a, "."); step = a[1]; kind = "step" }
      /^LINE / { kind = "line" }
      /^DIAGNOSIS:/ { kind = "diagnosis" }
      /^CARD/ { kind = "card" }
      /^([0-9]+[a-z]?\. |LINE |DIAGNOSIS:|CARD)/ { print ts, repo, slug, step, kind, "ledger.md:" NR, $0 }' "$abs/ledger.md"
  fi
  if [ -s "$abs/decisions.md" ]; then
    ts=$(file_ts "$abs/decisions.md"); [ -n "${ATLAS_REC:-}" ] && ts=$now
    awk -v ts="$ts" -v repo="$repo" -v slug="$slug" 'BEGIN { OFS = "\t" }
      function flush() { if (head != "") { print ts, repo, slug, step, "verdict", vline ? "decisions.md:" vline : "decisions.md:" hline, role ": " (v != "" ? v : "(no verdict line)"); } head = "" }
      { gsub(/\t/, " ") }
      /^## Step [0-9]+ · / { flush(); head = $0; hline = NR; vline = 0; v = ""; want = 0
        step = $0; sub(/^## Step /, "", step); sub(/ .*/, "", step)
        role = $0; sub(/^## Step [0-9]+ · /, "", role); next }
      /^## / { flush(); next }
      head != "" && !vline && want && NF { v = $0; vline = NR; want = 0; next }
      head != "" && !vline && /[Vv]erdict/ {
        l = $0; gsub(/[*`#>]/, "", l); sub(/^[ \t]*([0-9]+\.)?[ \t]*/, "", l)
        if (l !~ /^[Vv]erdict/) next
        if (l ~ /^[Vv]erdict:?[ \t]*$/) { want = 1; next }
        sub(/^[Vv]erdict:?[ \t]*/, "", l); v = l; vline = NR }
      END { flush() }' "$abs/decisions.md"
  fi
  [ "${ATLAS_REC:-}" = none ] && return 0
  for f in card answer; do
    [ -s "$abs/$f.md" ] || continue
    ts=$(file_ts "$abs/$f.md"); local src="$f.md:1" first=""
    if [ -n "${ATLAS_REC:-}" ]; then
      ts=$now
      first=$(awk 'NF { sub(/^[ \t]+/, ""); sub(/[ \t]+$/, ""); print; exit }' "$abs/$f.md")
      local at=""; [ -n "$first" ] && [ -s "$abs/decisions.md" ] &&
        at=$(grep -nF -- "$first" "$abs/decisions.md" | tail -n1 | cut -d: -f1)
      src="decisions.md:${at:-0}"
      [ -z "$at" ] && src="ledger.md:$(wc -l < "$abs/ledger.md" | tr -d ' ')"
    fi
    awk -v ts="$ts" -v repo="$repo" -v slug="$slug" -v kind="$f" -v src="$src" 'BEGIN { OFS = "\t" }
      NF { gsub(/\t/, " "); t = (t == "" ? "" : t " ") $0; if (++n >= 3) exit }
      END { if (t != "") print ts, repo, slug, "-", kind, src, substr(t, 1, 600) }' "$abs/$f.md"
  done
}

# Append rows on stdin to the store, skipping any whose repo+slug+source+kind is already there.
atlas_append() {
  local store; store="$(atlas_dir)/rows.tsv"
  mkdir -p "$(dirname "$store")" && touch "$store" || die "cannot write $store"
  awk -F'\t' 'FILENAME == ARGV[1] { seen[$2 "\t" $3 "\t" $6 "\t" $5] = 1; next }
              { k = $2 "\t" $3 "\t" $6 "\t" $5; if (!(k in seen)) { seen[k] = 1; print; n++ } }
              END { print n + 0 > "/dev/stderr" }' "$store" - 2>"$store.n" >> "$store"
  cat "$store.n"; rm -f "$store.n"
}

# Record the events of one run after a ledger write. Idempotent: rows already stored are skipped.
atlas_record() {
  local dir=$1 mode=none
  tail -n1 "$dir/ledger.md" | grep -q '^CARD' && mode=card
  ATLAS_REC=$mode atlas_rows_for_run "$dir" | atlas_append >/dev/null
}

atlas_import() {
  [ $# -ge 1 ] || die "usage: sv.sh atlas import <run dir>..."
  local d added=0 n total=0
  for d in "$@"; do
    [ -d "$d" ] || { echo "sv: skipping $d (not a directory)" >&2; continue; }
    n=$(atlas_rows_for_run "$d" | atlas_append); added=$((added + n)); total=$((total + 1))
  done
  echo "atlas: $added new rows from $total run folders into $(atlas_dir)/rows.tsv"
}

# atlas_query <terms> <repo> <run> <since-ts> <limit> <all>: cited rows, one line each.
# Terms and row text fold - _ / . to spaces; terms under 2 chars are dropped. A row matches on any term
# (every term with all=1). Ranked by distinct terms matched, then newest; each row starts with [k/n].
atlas_query() {
  local store; store="$(atlas_dir)/rows.tsv"
  [ -s "$store" ] || { echo "atlas: empty, nothing imported or recorded yet"; return 0; }
  awk -F'\t' -v terms="$1" -v repo="$2" -v run="$3" -v since="${4:-0}" -v all="${6:-0}" '
    function fold(x) { x = tolower(x); gsub(/[-_\/.]/, " ", x); return x }
    BEGIN {
      m = split(fold(terms), R, /[ \t]+/); nt = 0
      for (i = 1; i <= m; i++) if (length(R[i]) >= 2 && !(R[i] in seen)) { seen[R[i]] = 1; T[++nt] = R[i] }
    }
    { row[NR] = $0 }
    END {
      for (i = NR; i >= 1; i--) {   # reverse append order, so the stable sort keeps later appends first on ties
        split(row[i], f, "\t")
        if (since + 0 > f[1] + 0) continue
        if (repo != "" && index(tolower(f[2]), tolower(repo)) == 0) continue
        if (run != "" && f[3] != run) continue
        hay = fold(f[3] " " f[7]); k = 0
        for (t = 1; t <= nt; t++) if (index(hay, T[t])) k++
        if (nt > 0 && (all ? k < nt : k == 0)) continue
        print k "\t" f[1] "\t" (nt > 0 ? "[" k "/" nt "] " : "") f[2] "/" f[3] " step " f[4] " " f[5] " " f[6] ": " f[7]
      }
    }' "$store" | sort -s -t$'\t' -k1,1nr -k2,2nr | cut -f3- | awk -v lim="$5" -v w="$ATLAS_WIDTH" '
      { total++; if (total <= lim) print (length($0) > w ? substr($0, 1, w - 3) "..." : $0) }
      END { if (total > lim) print "atlas: " total - lim " more rows, narrow the terms or raise --limit"
            else if (total == 0) print "atlas: no rows" }'
}

cmd_atlas() {
  local sub=${1:-}; shift || true
  case "$sub" in
    import) atlas_import "$@" ;;
    record) [ $# -eq 1 ] || die "usage: sv.sh atlas record <slug>"
            atlas_record "$(run_dir "$1")"; echo "atlas: recorded $1" ;;
    search|run)
      local terms="" repo="" run="" since=0 limit=$ATLAS_LIMIT_DEFAULT all=0
      if [ "$sub" = run ]; then [ $# -ge 1 ] || die "usage: sv.sh atlas run <slug>"; run=$1; shift; else
        [ $# -ge 1 ] || die "usage: sv.sh atlas search '<terms>' [--repo R] [--run S] [--since D] [--limit N]"; terms=$1; shift; fi
      while [ $# -gt 0 ]; do
        case "$1" in
          --repo)  repo=${2:-}; shift 2 ;;
          --run)   run=${2:-}; shift 2 ;;
          --since) since=$(date_ts "${2:-}"); shift 2 ;;
          --limit) limit=${2:-}; shift 2 ;;
          --all)   all=1; shift ;;
          *) die "unknown flag $1" ;;
        esac
      done
      [[ "$limit" =~ ^[0-9]+$ ]] || die "--limit takes a number"
      atlas_query "$terms" "$repo" "$run" "$since" "$limit" "$all" ;;
    *) die "usage: sv.sh atlas import|search|run" ;;
  esac
}

cmd=${1:-}; shift || true
case "$cmd" in
  principles) cmd_principles "$@" ;;
  prompt)     cmd_prompt "$@" ;;
  ledger)     cmd_ledger "$@" ;;
  next)       cmd_next "$@" ;;
  atlas)      cmd_atlas "$@" ;;
  loop)       cmd_loop "$@" ;;
  lessons)    cmd_lessons "$@" ;;
  carry)      cmd_carry "$@" ;;
  *) sed -n '2,24p' "$0"; exit 1 ;;
esac
