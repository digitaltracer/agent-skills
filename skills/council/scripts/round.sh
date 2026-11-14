#!/usr/bin/env bash
# Runs one council round against live agents, or extracts an answer from a transcript.
#
#   round.sh run <stage-dir> <scratch-dir> <round> <agent>...
#       Reads <stage-dir>/r<round>/<name>.prompt.md for each agent, prompts them all
#       concurrently, waits, re-waits the slow ones concurrently once, reads each
#       transcript and writes <stage-dir>/r<round>/<name>.answer.md, or <name>.missing
#       with the cause and the transcript tail. Writes <stage-dir>/r<round>/status.tsv
#       (name, status, file) only when the round is over, so its presence means the
#       round completed. Statuses: answered, blocked, stalled, missing, error:<code>.
#       An <agent> is <name> under herdr and <name>=<terminal>, such as api-a1=t7, under hc.
#   round.sh extract <name> <round> <raw-file>
#       Prints the answer between the marker lines. Exit 3: no start marker, 4: no end
#       marker, 5: empty body.
#
# Env: COUNCIL_TIMEOUT_MS (default 540000), COUNCIL_READ_LINES (default 600),
#      COUNCIL_BACKEND (herdr or hc; default from HERDR_ENV, then HC_TERMINAL_ID).
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
T="${COUNCIL_TIMEOUT_MS:-540000}"
LINES="${COUNCIL_READ_LINES:-600}"
STATUS=""

usage() { sed -n '2,17p' "$0" >&2; exit 2; }

extract() { python3 "$HERE/extract.py" "ROUND $2 $1" "END ROUND $2" "$3"; }

record() { printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$STATUS"; }

run() {
  [ $# -ge 4 ] || usage
  local D="$1" S="$2" N="$3"; shift 3
  local R="$D/r$N" W="$S/$(basename "$D")-r$N" spec name target
  mkdir -p "$R" "$W"
  STATUS="$W/status.partial"; : > "$STATUS"
  printf 'started\t%s\n' "$(date -u +%FT%TZ)" > "$R/timing.tsv"
  for spec in "$@"; do
    name="${spec%%=*}"
    [ -f "$R/$name.prompt.md" ] || { echo "no prompt at $R/$name.prompt.md" >&2; exit 2; }
  done
  for spec in "$@"; do
    name="${spec%%=*}"; target="${spec#*=}"
    be_prompt "$target" "$R/$name.prompt.md" "$W/$name.wait.json" &
  done
  wait
  # Agents still working after the first wait get one more, all at the same time.
  for spec in "$@"; do
    name="${spec%%=*}"; target="${spec#*=}"
    if [ "$(be_outcome "$W/$name.wait.json")" = timeout ]; then
      be_wait "$target" "$W/$name.wait2.json" &
    fi
  done
  wait
  for spec in "$@"; do
    name="${spec%%=*}"; target="${spec#*=}"
    local w="$W/$name.wait.json" out="" raw="" rc=0 why=""
    [ -f "$W/$name.wait2.json" ] && w="$W/$name.wait2.json"
    out=$(be_outcome "$w")
    case "$out" in
      settled|timeout) ;;
      *) record "$name" "$out" "$w"; continue ;;
    esac
    raw="$W/$name.raw.txt"
    be_read "$target" "$LINES" "$raw"
    extract "$name" "$N" "$raw" > "$R/$name.answer.md"; rc=$?
    if [ $rc -ne 0 ]; then
      be_read "$target" 2000 "$raw"
      extract "$name" "$N" "$raw" > "$R/$name.answer.md"; rc=$?
    fi
    if [ $rc -eq 0 ]; then record "$name" answered "$R/$name.answer.md"; continue; fi
    rm -f "$R/$name.answer.md"
    case $rc in
      3) why="no start marker" ;;
      4) why="no end marker" ;;
      5) why="empty answer" ;;
      *) why="extract failed ($rc)" ;;
    esac
    [ "$out" = timeout ] && why="$why after two timed-out waits"
    {
      echo "agent: $name"; echo "round: $N"; echo "cause: $why"
      echo "wait result: $w"; echo "transcript: $raw"; echo
      echo "--- transcript tail"; tail -n 40 "$raw"
    } > "$R/$name.missing"
    record "$name" missing "$R/$name.missing"
  done
  printf 'ended\t%s\n' "$(date -u +%FT%TZ)" >> "$R/timing.tsv"
  mv "$STATUS" "$R/status.tsv"
  cat "$R/status.tsv"
}

case "${1:-}" in
  run)
    . "$HERE/backend.sh"
    for tool in "$BACKEND" jq python3; do
      command -v "$tool" > /dev/null || { echo "$tool not found" >&2; exit 2; }
    done
    shift; run "$@" ;;
  extract) [ $# -eq 4 ] || usage; extract "$2" "$3" "$4" ;;
  *) usage ;;
esac
