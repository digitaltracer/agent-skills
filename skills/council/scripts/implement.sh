#!/usr/bin/env bash
# Starts the implementer's turn, or resumes waiting for it, and extracts its report.
#
#   implement.sh run  <implement-dir> <scratch-dir> <agent>
#       Sends <implement-dir>/prompt.md to the agent, then waits as below.
#   implement.sh wait <implement-dir> <scratch-dir> <agent>
#       Waits without prompting, for resuming after the user answered a prompt.
#   An <agent> is <name> under herdr and <name>=<terminal>, such as api-impl=t7, under hc.
#
# Waits in chunks until the agent settles or COUNCIL_IMPLEMENT_CAP_MIN minutes pass
# (default 120). Writes <implement-dir>/status: one of answered, blocked, stalled,
# timeout, missing, error:<code>, then a tab and the file to read. On answered, the
# report between `IMPLEMENT <name> <turn>` and `END IMPLEMENT <turn>` is in
# <implement-dir>/report.md, where <turn> is the implement-dir basename (implement,
# fix1, fix2), so a report from an earlier turn cannot pass for this one. A turn that
# ends with background shells or monitors still running counts as unsettled until it resumes.
#
# Env: COUNCIL_TIMEOUT_MS (chunk, default 540000), COUNCIL_IMPLEMENT_CAP_MIN (default 120),
#      COUNCIL_READ_LINES (default 3000), COUNCIL_BACKEND (herdr or hc; default from
#      HERDR_ENV, then HC_TERMINAL_ID).
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
T="${COUNCIL_TIMEOUT_MS:-540000}"
CAP="${COUNCIL_IMPLEMENT_CAP_MIN:-120}"
LINES="${COUNCIL_READ_LINES:-3000}"
DIR=""

usage() { sed -n '2,20p' "$0" >&2; exit 2; }

finish() { printf '%s\t%s\n' "$1" "$2" > "$DIR/status"; printf 'ended\t%s\t%s\n' "$(date -u +%FT%TZ)" "$1" >> "$DIR/timing.tsv"; cat "$DIR/status"; exit 0; }

# The helpers below share main's locals through bash's dynamic scoping.
next() { n=$((n + 1)); w="$W/$name.wait$n.json"; }

# Re-waits on the result in $w in chunks until the agent settles, then stops on any other outcome.
settle() {
  while :; do
    out=$(be_outcome "$w")
    [ "$out" = timeout ] || break
    [ "$(date +%s)" -lt "$deadline" ] || finish timeout "$w"
    next; be_wait "$target" "$w"
  done
  [ "$out" = settled ] || finish "$out" "$w"
}

# Claude's footer lists background shells and monitors, such as "1 shell, 1 monitor"; it resumes when they end.
pending() { grep -v '^[[:space:]]*$' "$1" | tail -n 6 | grep -Eq '[0-9]+ (shell|monitor)s?([^[:alnum:]]|$)'; }

# Waits for a turn parked on background work to resume, or for that work to end without resuming it.
until_resumed() {
  local tail="$W/$name.tail.txt"
  while [ "$(date +%s)" -lt "$deadline" ]; do
    next; be_wait_working "$target" "$w"
    [ "$(be_outcome "$w")" = timeout ] || return 0
    be_read "$target" 40 "$tail"
    pending "$tail" || return 0
  done
  finish timeout "$w"
}

main() {
  local mode="$1" name="${4%%=*}" target="${4#*=}" S="$3"
  DIR="$2"
  local W="$S/$(basename "$DIR")"
  mkdir -p "$DIR" "$W"
  printf '%s\t%s\n' "$mode" "$(date -u +%FT%TZ)" >> "$DIR/timing.tsv"
  local w="$W/$name.wait.json" out="" n=0 raw="" rc=0
  local deadline=$(( $(date +%s) + CAP * 60 ))
  if [ "$mode" = run ]; then
    [ -f "$DIR/prompt.md" ] || { echo "no prompt at $DIR/prompt.md" >&2; exit 2; }
    be_prompt "$target" "$DIR/prompt.md" "$w"
  else
    be_wait "$target" "$w"
  fi
  local turn; turn="$(basename "$DIR")"
  raw="$W/$name.raw.txt"
  while :; do
    settle
    be_read "$target" "$LINES" "$raw"
    python3 "$HERE/extract.py" "IMPLEMENT $name $turn" "END IMPLEMENT $turn" "$raw" > "$DIR/report.md"; rc=$?
    [ $rc -eq 0 ] && finish answered "$DIR/report.md"
    rm -f "$DIR/report.md"
    pending "$raw" || break
    until_resumed
    next; be_wait "$target" "$w"
  done
  {
    echo "agent: $name"; echo "cause: no report between markers (exit $rc)"
    echo "wait result: $w"; echo "transcript: $raw"; echo
    echo "--- transcript tail"; tail -n 60 "$raw"
  } > "$DIR/missing.md"
  finish missing "$DIR/missing.md"
}

case "${1:-}" in
  run|wait)
    [ $# -eq 4 ] || usage
    . "$HERE/backend.sh"
    for tool in "$BACKEND" jq python3; do
      command -v "$tool" > /dev/null || { echo "$tool not found" >&2; exit 2; }
    done
    main "$@" ;;
  *) usage ;;
esac
