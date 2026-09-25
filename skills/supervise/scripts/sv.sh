#!/usr/bin/env bash
# Mechanical helpers for the supervise skill. The dispatcher calls these so it
# never retypes files into its own context.
#
#   sv.sh principles <slug> <kind>...          merge principle files into principles.merged.md
#   sv.sh prompt <slug> <role> [item] [--feedback-stdin]
#                                              assemble a judge/worker prompt file, print its path
#   sv.sh ledger <slug> <line>                 append one ledger line, enforcing the length cap
#   sv.sh next <slug> [value]                  read or set the run's next phase
#   sv.sh loop <slug> [claude args...]         run the supervision loop, one fresh session per chunk
#
# Roles: gate, reviewer, diagnostician (judges); propose, execute, collect (workers).
# Paths are relative to the project root, where .supervisor/ lives.

set -uo pipefail

SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STEP_CAP=300
NOTE_CAP=400
BRIEF_WARN_BYTES=6000
PRINCIPLES_WARN_BYTES=6000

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

cmd_principles() {
  local run; run=$(run_dir "$1"); shift
  local out="$run/principles.merged.md" kind f
  : > "$out"
  for kind in "$@"; do
    for f in "$SKILL_DIR/principles/$kind.md" "$HOME/.claude/supervisor/principles/$kind.md"; do
      [ -f "$f" ] && { cat "$f"; echo; } >> "$out"
    done
  done
  [ -f .supervisor/principles.md ] && cat .supervisor/principles.md >> "$out"
  local size; size=$(wc -c < "$out")
  [ "$size" -gt "$PRINCIPLES_WARN_BYTES" ] &&
    echo "sv: warning: merged principles are $size bytes; every judge reads them each step. Offer the human a pruning card." >&2
  echo "$out"
}

judge_footer() {
  local run=$1 heading=$2 reply=$3
  cat <<EOF

## Where your output goes

Append your full output to \`$run/decisions.md\` in one shell append (\`cat >> $run/decisions.md <<'EOF_OUT'\`), starting with this exact heading line:

$heading

Then reply with only: $reply
Do not call memory or recall tools (team-memory or similar). Everything you need is above or in the repo.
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
  echo "Do not call memory or recall tools (team-memory or similar). Everything you need is above or in the repo."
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
    gate|reviewer|diagnostician) ;;
    *) die "unknown role: $role" ;;
  esac

  local file="$run/.prompts/step-$(printf %02d "$step")-$role.md"
  n=1; while [ -e "$file" ]; do n=$((n + 1)); file="$run/.prompts/step-$(printf %02d "$step")-$role-$n.md"; done

  {
    echo "# Step $step · $role"
    section "Brief"; cat "$run/brief.md"
    case "$role" in
      gate|reviewer|diagnostician)
        section "Principles"; cat "$run/principles.merged.md" 2>/dev/null ;;
    esac
    section "Ledger"; cat "$run/ledger.md" 2>/dev/null
    case "$role" in
      propose|execute|collect)
        local diag; diag=$(latest_diagnosis "$run")
        [ -n "$diag" ] && { section "Latest diagnosis"; printf '%s\n' "$diag"; } ;;
    esac
    case "$role" in
      gate)     section "Proposal"; cat "$item" ;;
      execute)  section "Approved proposal"; cat "$item" ;;
      reviewer) section "Outputs"; echo "Output directory: \`$(dirname "$item")/\`"; echo; echo "Worker's summary:"; echo; cat "$item" ;;
      collect)  section "Launch summary"; cat "$item"
                section "Wait output (last 30 lines)"; tail -n 30 "$run/wait.log" 2>/dev/null ;;
    esac
    [ -n "$feedback" ] && { section "Feedback to address"; printf '%s\n' "$feedback"; }
    case "$role" in
      gate)          judge_footer "$run" "$(decision_heading "$run" "$step" gate)" "your Verdict line." ;;
      reviewer)      judge_footer "$run" "$(decision_heading "$run" "$step" reviewer)" "your Goal moved line and your Verdict line." ;;
      diagnostician) judge_footer "$run" "$(decision_heading "$run" "$step" diagnostician)" "the three lines of section 1 and your Verdict line." ;;
      *)             worker_footer "$role" "$run" "$step" "$out" ;;
    esac
  } > "$file"
  echo "$file"
}

cmd_ledger() {
  local run; run=$(run_dir "$1"); local line=$2 cap=$STEP_CAP
  case "$line" in *$'\n'*) die "ledger entries are one line" ;; esac
  case "$line" in DIAGNOSIS:*|CARD*) cap=$NOTE_CAP ;; esac
  [ "${#line}" -le "$cap" ] || die "ledger line is ${#line} characters, cap is $cap. Shorten it; detail belongs in decisions.md."
  printf '%s\n' "$line" >> "$run/ledger.md"
}

cmd_next() {
  local run; run=$(run_dir "$1")
  if [ $# -ge 2 ]; then printf '%s\n' "$2" > "$run/next"; else head -n1 "$run/next" 2>/dev/null; fi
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

cmd=${1:-}; shift || true
case "$cmd" in
  principles) cmd_principles "$@" ;;
  prompt)     cmd_prompt "$@" ;;
  ledger)     cmd_ledger "$@" ;;
  next)       cmd_next "$@" ;;
  loop)       cmd_loop "$@" ;;
  *) sed -n '2,13p' "$0"; exit 1 ;;
esac
