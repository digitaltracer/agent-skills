#!/usr/bin/env bash
# The orchestrator's own context: measures it, and restarts the session in its tab.
#
#   handoff.sh hook
#       Claude Code Stop hook: reads the hook's JSON on stdin at the end of every turn. Acts
#       only in a session that leads a council task, which is one whose id is on the
#       `session:` line of a state.md with `status: active`. Past the warn limit it tells
#       the person once. Past the handoff limit it keeps the turn from ending and tells the
#       session to hand off, at most once every ten minutes. Silent everywhere else.
#   handoff.sh check
#       Prints <verdict><TAB><tokens><TAB><warn limit><TAB><handoff limit> for the session
#       that runs it. Verdicts: ok, warn, handoff, and unknown when the size cannot be read.
#   handoff.sh restart <task-folder>
#       Checks that a restart can work, then goes on in the background and returns at once.
#       Once the caller's turn has ended it types /clear and then /council resume <task>
#       into the caller's own terminal, so a fresh session takes the run over in the same
#       tab. It types only into an input box that holds nothing else: a draft the person
#       left there is put back as it was and tried again later.
#       Exit 0: started. 3: cannot work here, with the reason. 4: this task was restarted
#       moments ago. On 3 and 4 nothing was typed; the person types the two lines.
#
# hc only: the restart presses keys with `hc keys`, which herdr has no counterpart for. A
# task folder named with anything but lowercase letters, digits, hyphens and dots cannot be
# typed that way, and gets exit 3.
# The log is <task-folder>/.scratch/restart.log.
#
# Env: COUNCIL_WARN_AT (tokens, default 450000), COUNCIL_HANDOFF_AT (default 600000),
#      COUNCIL_RESTART_TURN_S (wait for the caller's turn to end, default 600),
#      COUNCIL_RESTART_BOX_S (wait for a free input box, default 300),
#      COUNCIL_RESTART_GAP_S (least time between two restarts of a task, default 120),
#      COUNCIL_HANDOFF_ASK_S (least time between two handoff requests from the hook, default 600).
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
WARN="${COUNCIL_WARN_AT:-450000}"
LIMIT="${COUNCIL_HANDOFF_AT:-600000}"
TURN_S="${COUNCIL_RESTART_TURN_S:-600}"
BOX_S="${COUNCIL_RESTART_BOX_S:-300}"
GAP_S="${COUNCIL_RESTART_GAP_S:-120}"
ASK_S="${COUNCIL_HANDOFF_ASK_S:-600}"
SID="${CLAUDE_CODE_SESSION_ID:-}"

usage() { sed -n '2,31p' "$0" >&2; exit 2; }

check() {
  local m tokens verdict=ok
  if [ -z "$SID" ] || ! m=$(python3 "$HERE/context.py" claude "$SID" 2> /dev/null); then
    printf 'unknown\t0\t%s\t%s\n' "$WARN" "$LIMIT"; return 0
  fi
  tokens="${m%%$'\t'*}"
  [ "$tokens" -ge "$WARN" ] && verdict=warn
  [ "$tokens" -ge "$LIMIT" ] && verdict=handoff
  printf '%s\t%s\t%s\t%s\n' "$verdict" "$tokens" "$WARN" "$LIMIT"
}

# Prints the task folder this session leads: first among the tasks of the folders the session
# works in, then among the task folders its own log names, for a task kept in another repo.
led_task() {
  local sid="$1" cwd="$2" log="$3" root f
  {
    for root in "${CLAUDE_PROJECT_DIR:-}" "$cwd"; do
      [ -n "$root" ] && ls -d "$root"/.agents/tasks/*/ 2> /dev/null
    done
    [ -f "$log" ] && grep -o '/[^" \\]*/\.agents/tasks/[A-Za-z0-9._-]*' "$log" 2> /dev/null | sort -u
  } | while read -r f; do
    f="${f%/}/state.md"
    if grep -qx "session: $sid" "$f" 2> /dev/null && grep -qx 'status: active' "$f"; then
      dirname "$f"; break
    fi
  done
}

hook() {
  local input sid cwd log D out verdict tokens mark now
  command -v jq > /dev/null || exit 0
  input="$(cat)"
  sid="$(printf '%s' "$input" | jq -r '.session_id // empty' 2> /dev/null)"
  [ -n "$sid" ] || exit 0
  # A turn the hook already kept open ends without a second look.
  [ "$(printf '%s' "$input" | jq -r '.stop_hook_active // false' 2> /dev/null)" = true ] && exit 0
  cwd="$(printf '%s' "$input" | jq -r '.cwd // empty' 2> /dev/null)"
  log="$(printf '%s' "$input" | jq -r '.transcript_path // empty' 2> /dev/null)"
  D="$(led_task "$sid" "$cwd" "$log")"
  [ -n "$D" ] || exit 0
  SID="$sid"; out="$(check)"
  verdict="${out%%$'\t'*}"; tokens="$(printf '%s' "$out" | cut -f2)"
  mkdir -p "$D/.scratch" && [ -f "$D/.scratch/.gitignore" ] || printf '*\n' > "$D/.scratch/.gitignore"
  now="$(date +%s)"
  case "$verdict" in
    handoff)
      mark="$D/.scratch/handoff.asked"
      [ -f "$mark" ] && [ $(( now - $(cat "$mark" 2> /dev/null || echo 0) )) -lt "$ASK_S" ] && exit 0
      echo "$now" > "$mark"
      jq -cn --arg r "Council context check: this session is at $tokens tokens, past the handoff limit of $LIMIT. Hand the run off now, as \"Handing off\" in the council skill says: rewrite $D/state.md in full, tell the user in two lines at most, run handoff.sh restart \"$D\" alone as the last action, and end the turn." \
        '{decision: "block", reason: $r}' ;;
    warn)
      mark="$D/.scratch/warned.$sid"
      [ -f "$mark" ] && exit 0
      : > "$mark"
      jq -cn --arg m "Council: this session's context is at $tokens tokens. It hands the run to a fresh session at $LIMIT, or sooner if you type /council handoff." \
        '{systemMessage: $m}' ;;
  esac
  exit 0
}

say() { printf '%s %s\n' "$(date +%T)" "$*" >> "$LOG"; }
state() { hc get "$TERM_ID" 2> /dev/null | jq -r '.status.state // "none"'; }
session_log() { ls -t "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$SID".jsonl 2> /dev/null | head -n 1; }
turns_ended() { [ -n "$1" ] && [ -f "$1" ] && { grep -c '"subtype":"turn_duration"' "$1" || true; } || echo 0; }

# What the input box holds, with all blanks removed: the lines between the screen's last two rules.
box() {
  hc read "$TERM_ID" --lines 0 2> /dev/null | python3 -c '
import re, sys
lines = sys.stdin.read().splitlines()
rules = [i for i, l in enumerate(lines) if len(l.strip()) >= 20 and set(l.strip()) == {"─"}]
if len(rules) < 2:
    sys.exit(1)
body = lines[rules[-2] + 1:rules[-1]]
if body:
    body[0] = re.sub(r"^\s*\S\s", "", body[0], count=1)
print(re.sub(r"\s+", "", "".join(body)))
'
}

# Presses a string one key at a time. Pressed keys are not wrapped in hc message tags, as sent text is.
press() {
  local s="$1" i ch keys=()
  for ((i = 0; i < ${#s}; i++)); do
    ch="${s:i:1}"; [ "$ch" = " " ] && ch=space
    keys+=("$ch")
  done
  hc keys "$TERM_ID" "${keys[@]}" > /dev/null 2>> "$LOG"
}

erase() {
  local i keys=()
  for ((i = 0; i < $1; i++)); do keys+=(backspace); done
  hc keys "$TERM_ID" "${keys[@]}" > /dev/null 2>> "$LOG"
}

# Types a line and submits it only if it is alone in the input box. Otherwise takes it out again and retries.
submit() {
  local line="$1" want got deadline=$(( $(date +%s) + BOX_S ))
  want="$(printf '%s' "$line" | tr -d '[:space:]')"
  while :; do
    # A refused press typed nothing, so there is nothing to take out.
    press "$line" || { say "hc refused to press \"$line\""; return 1; }
    sleep 1
    got="$(box)"
    if [ "$got" = "$want" ]; then
      hc keys "$TERM_ID" enter > /dev/null 2>> "$LOG"
      say "submitted: $line"; return 0
    fi
    erase "${#line}"
    say "input box in use, holds \"$got\": took \"$line\" out again"
    [ "$(date +%s)" -lt "$deadline" ] || return 1
    sleep 15
  done
}

# Tells whoever is in the tab what to type, through hc, which holds a message while a person is typing.
give_up() {
  say "gave up: $1"
  hc send "$TERM_ID" "Council handoff: this tab was not restarted ($1). Tell the user to type $2" > /dev/null 2>> "$LOG"
  exit 1
}

restart() {
  local D="$1" task log0 n0 waited=0
  task="$(basename "$D")"
  log0="$(session_log)"; n0="$(turns_ended "$log0")"
  say "restart of $task in $TERM_ID, session ${SID:-unknown}, state $(state)"
  # The turn is over when the session log gains a turn record, or hc stops calling the terminal working.
  # hc keeps calling it working while a background script runs, so the log is asked first.
  while [ "$(turns_ended "$log0")" -le "$n0" ] && [ "$(state)" = working ]; do
    [ "$waited" -lt "$TURN_S" ] || give_up "the turn did not end in ${TURN_S}s" "/clear and then /council resume $task"
    sleep 2; waited=$((waited + 2))
  done
  say "turn over after ${waited}s, state $(state)"
  sleep 2
  submit "/clear" || give_up "the input box stayed in use" "/clear and then /council resume $task"
  sleep 4
  submit "/council resume $task" || give_up "the tab was cleared, then the input box stayed in use" "/council resume $task"
  date +%s > "$D/.scratch/restart.last"
  say "restarted"
}

case "${1:-}" in
  hook) hook ;;
  check) [ $# -eq 1 ] || usage; check ;;
  restart)
    [ $# -eq 2 ] || usage
    D="$(cd "$2" 2> /dev/null && pwd)" || { echo "no task folder at $2"; exit 3; }
    TERM_ID="${HC_TERMINAL_ID:-}"
    [ -n "$TERM_ID" ] || { echo "not in a herdr-core terminal: type /clear, then /council resume $(basename "$D")"; exit 3; }
    for tool in hc jq python3; do
      command -v "$tool" > /dev/null || { echo "$tool not found"; exit 3; }
    done
    grep -qx 'status: active' "$D/state.md" 2> /dev/null || { echo "no active state file at $D/state.md: write it first"; exit 3; }
    # hc presses lowercase letters, digits, hyphens and dots as they are; not underscores or capitals.
    case "$(basename "$D")" in
      *[!a-z0-9.-]*) echo "the task folder's name has a character hc cannot type: type /clear, then /council resume $(basename "$D")"; exit 3 ;;
    esac
    fg="$(hc get "$TERM_ID" 2> /dev/null | jq -r '.foreground.argv[0] // empty')"
    [ "$(basename "${fg:-none}")" = claude ] || { echo "terminal $TERM_ID is not running Claude Code"; exit 3; }
    mkdir -p "$D/.scratch" && [ -f "$D/.scratch/.gitignore" ] || printf '*\n' > "$D/.scratch/.gitignore"
    last="$(cat "$D/.scratch/restart.last" 2> /dev/null || echo 0)"
    if [ $(( $(date +%s) - last )) -lt "$GAP_S" ]; then
      echo "this task was restarted $(( $(date +%s) - last ))s ago: not restarting again"; exit 4
    fi
    LOG="$D/.scratch/restart.log"
    if [ "${COUNCIL_RESTART_DETACHED:-}" != 1 ]; then
      COUNCIL_RESTART_DETACHED=1 nohup "$0" restart "$D" > /dev/null 2>&1 &
      echo "started: when this turn ends, this tab clears and runs /council resume $(basename "$D"). End the turn now."
      exit 0
    fi
    restart "$D" ;;
  *) usage ;;
esac
