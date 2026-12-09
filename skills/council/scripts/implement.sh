#!/usr/bin/env bash
# Works one implementer through a queue of turns, one plan step or review finding per
# turn, and returns when the queue is done, the agent's context is past the limit, or a
# turn does not end well.
#
#   implement.sh run  <queue-dir> <scratch-dir> <agent> <log>
#       Sends each unfinished entry of <queue-dir>/queue.tsv to the agent, in order.
#   implement.sh wait <queue-dir> <scratch-dir> <agent> <log>
#       First waits, without prompting, for the turn named in <queue-dir>/current, for
#       resuming after the user answered a prompt. Then goes on as run does.
#   An <agent> is <name> under herdr and <name>=<terminal>, such as api-impl=t7, under hc.
#   A <log> says where the agent's context size is read: claude:<session uuid>, or codex.
#
# The orchestrator writes into <queue-dir>:
#   brief.md    the agent's standing instructions; every turn's prompt points at it
#   queue.tsv   one turn per line, <id><TAB><what to do>; ids use letters, digits, . _ -
#   repos       optional, one checkout per line; a turn reported done must move a HEAD
# An entry whose <id>/status says done or skipped is passed over; the orchestrator may
# write skipped itself. The script writes <id>/prompt.md, <id>/report.md and <id>/status,
# context.tsv (time, agent, the turn about to start, tokens, limit), timing.tsv, current
# (the turn in flight), transcripts/<name>.txt, and status: an outcome, the turn it
# concerns and a file to read, tab-separated. Outcomes:
#   finished   every entry is done
#   rotate     before the turn named, the agent's context was past the limit, or could
#              not be read after a turn: a fresh agent takes over from that turn
#   stopped    the agent reported it cannot finish the turn's work
#   nocommit   the agent reported done and no HEAD in repos moved
#   blocked, stalled, timeout, missing, error:<code>   how the turn's wait ended
# The report of a turn sits between `IMPLEMENT <name> <tag>` and `END IMPLEMENT <tag>`,
# where <tag> is the queue-dir basename, a hyphen and the id, such as implement-s3, and
# implement-s3.2 when the turn is sent a second time, so a report from another turn or an
# earlier try cannot pass for this one. A turn that ends with background shells or
# monitors still running counts as unsettled until it resumes.
#
# Env: COUNCIL_CONTEXT_LIMIT (tokens, default 350000; lowered to half the model's window
#      when the log records a smaller one), COUNCIL_IMPLEMENT_CAP_MIN (per turn, default
#      120), COUNCIL_TIMEOUT_MS (wait chunk, default 540000), COUNCIL_READ_LINES (default
#      3000), COUNCIL_TRANSCRIPT_LINES (default 20000), COUNCIL_BACKEND (herdr or hc;
#      default from HERDR_ENV, then HC_TERMINAL_ID).
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
T="${COUNCIL_TIMEOUT_MS:-540000}"
CAP="${COUNCIL_IMPLEMENT_CAP_MIN:-120}"
READ="${COUNCIL_READ_LINES:-3000}"
KEEP="${COUNCIL_TRANSCRIPT_LINES:-20000}"
LIMIT="${COUNCIL_CONTEXT_LIMIT:-350000}"
Q="" W="" name="" target="" log="" id="" turns=0

usage() { sed -n '2,39p' "$0" >&2; exit 2; }

now() { date -u +%FT%TZ; }

# Ends the run: keeps the transcript, says why it returned and what to read.
finish() {
  be_read "$target" "$KEEP" "$Q/transcripts/$name.txt"
  printf '%s\t%s\t%s\n' "$1" "${id:--}" "$2" > "$Q/status"
  cat "$Q/status"; exit 0
}

# Ends the turn in flight with an outcome other than done, then the run.
fail() {
  printf '%s\n' "$1" > "$Q/$id/status"
  printf 'ended\t%s\t%s\t%s\t%s\n' "$(now)" "$id" "$name" "$1" >> "$Q/timing.tsv"
  finish "$1" "$2"
}

heads() {
  local r
  [ -f "$Q/repos" ] || return 0
  while read -r r; do
    [ -n "$r" ] && git -C "$r" rev-parse HEAD < /dev/null 2> /dev/null
  done < "$Q/repos"
}

measure() {
  case "$log" in
    claude:*) python3 "$HERE/context.py" claude "${log#claude:}" ;;
    codex) python3 "$HERE/context.py" codex "IMPLEMENT $name " "$Q/transcripts/$name.started" ;;
  esac
}

# Returns the run with rotate when the context is past the limit or, after a turn, unreadable.
check() {
  local m tokens window limit="$LIMIT"
  if ! m=$(measure 2> /dev/null); then
    [ "$turns" -gt 0 ] || return 0
    printf '%s\t%s\t%s\tunread\t%s\n' "$(now)" "$name" "$id" "$limit" >> "$Q/context.tsv"
    finish rotate "$Q/context.tsv"
  fi
  tokens="${m%%$'\t'*}"; window="${m#*$'\t'}"
  [ "$window" -gt 0 ] && [ "$limit" -gt $((window / 2)) ] && limit=$((window / 2))
  printf '%s\t%s\t%s\t%s\t%s\n' "$(now)" "$name" "$id" "$tokens" "$limit" >> "$Q/context.tsv"
  [ "$tokens" -lt "$limit" ] || finish rotate "$Q/context.tsv"
}

prompt() {
  local tag="$1" task="$2"
  if [ "$BACKEND" = hc ]; then
    printf 'The council orchestrator in terminal %s opened this tab for the user. Its messages, this one included, are your tasks. Answer in your own pane and never with `hc send`.\n\n' "${HC_TERMINAL_ID:-unknown}"
  fi
  cat << EOF
You are $name. Your standing instructions are in $Q/brief.md. If you have not read that file in this session, read all of it now, before anything else. It applies to every turn.

This turn: $task

Do this and nothing beyond it, then stop. The next turn arrives as its own message. If this turn's work is already committed, or its result already recorded, do not redo it: check it and report it.

End with the turn report your standing instructions describe. It opens with a line containing only IMPLEMENT $name $tag and closes with a line containing only END IMPLEMENT $tag, and the line before the closing one is STATUS: done or STATUS: blocked.
EOF
}

# The helpers below share turn's locals through bash's dynamic scoping.
next() { n=$((n + 1)); w="$W/$name.$id.wait$n.json"; }

# Re-waits on the result in $w in chunks until the agent settles, then stops on any other outcome.
settle() {
  while :; do
    out=$(be_outcome "$w")
    [ "$out" = timeout ] || break
    [ "$(date +%s)" -lt "$deadline" ] || fail timeout "$w"
    next; be_wait "$target" "$w"
  done
  [ "$out" = settled ] || fail "$out" "$w"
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
  fail timeout "$w"
}

# turn send <what to do> | turn wait: runs the turn for $id to its report.
turn() {
  local how="$1" d="$Q/$id" tag tries out="" n=0 rc=0
  mkdir -p "$d"
  tries=$(cat "$d/tries" 2> /dev/null || echo 0)
  [ "$how" = send ] && tries=$((tries + 1)) && echo "$tries" > "$d/tries"
  tag="$(basename "$Q")-$id"
  [ "$tries" -gt 1 ] && tag="$tag.$tries"
  local w="$W/$name.$id.wait.json" raw="$W/$name.$id.raw.txt"
  local deadline=$(( $(date +%s) + CAP * 60 ))
  if [ "$how" = send ]; then
    [ -f "$d/report.md" ] && mv "$d/report.md" "$d/report.prev.md"
    prompt "$tag" "$2" > "$d/prompt.md"
    heads > "$d/heads"
    printf '%s\n' "$id" > "$Q/current"
    printf 'started\t%s\t%s\t%s\n' "$(now)" "$id" "$name" >> "$Q/timing.tsv"
    be_prompt "$target" "$d/prompt.md" "$w"
  else
    printf 'resumed\t%s\t%s\t%s\n' "$(now)" "$id" "$name" >> "$Q/timing.tsv"
    be_wait "$target" "$w"
  fi
  while :; do
    settle
    be_read "$target" "$READ" "$raw"
    python3 "$HERE/extract.py" "IMPLEMENT $name $tag" "END IMPLEMENT $tag" "$raw" > "$d/report.md"; rc=$?
    [ $rc -eq 0 ] && break
    rm -f "$d/report.md"
    if ! pending "$raw"; then
      {
        echo "agent: $name"; echo "turn: $id"; echo "cause: no report between markers (exit $rc)"
        echo "wait result: $w"; echo "transcript: $raw"; echo
        echo "--- transcript tail"; tail -n 60 "$raw"
      } > "$d/missing.md"
      rm -f "$Q/current"
      fail missing "$d/missing.md"
    fi
    until_resumed
    next; be_wait "$target" "$w"
  done
  rm -f "$Q/current"
  grep -Eiq 'STATUS:[^[:alnum:]]*done' "$d/report.md" || fail stopped "$d/report.md"
  if [ -s "$d/heads" ] && [ "$(heads)" = "$(cat "$d/heads")" ]; then fail nocommit "$d/report.md"; fi
  printf 'done\n' > "$d/status"
  printf 'ended\t%s\t%s\t%s\tdone\n' "$(now)" "$id" "$name" >> "$Q/timing.tsv"
  turns=$((turns + 1))
}

main() {
  local mode="$1" task m
  Q="$(cd "$2" 2> /dev/null && pwd)" || { echo "no queue folder at $2" >&2; exit 2; }
  name="${4%%=*}"; target="${4#*=}"; log="$5"
  case "$log" in
    claude:?*|codex) ;;
    *) echo "log must be claude:<session uuid> or codex" >&2; exit 2 ;;
  esac
  [ -f "$Q/brief.md" ] || { echo "no brief at $Q/brief.md" >&2; exit 2; }
  [ -s "$Q/queue.tsv" ] || { echo "no queue at $Q/queue.tsv" >&2; exit 2; }
  if grep -v '^$' "$Q/queue.tsv" | grep -Evq $'^[A-Za-z0-9._-]+\t.+'; then
    echo "queue.tsv: every line is <id><TAB><what to do>" >&2; exit 2
  fi
  W="$3/$(basename "$Q")"
  mkdir -p "$W" "$Q/transcripts"
  [ -f "$Q/transcripts/$name.started" ] || : > "$Q/transcripts/$name.started"
  rm -f "$Q/status"
  if [ "$mode" = wait ] && [ -s "$Q/current" ]; then
    id="$(cat "$Q/current")"
    turn wait
  fi
  while IFS=$'\t' read -r id task <&3; do
    [ -n "$id" ] || continue
    case "$(cat "$Q/$id/status" 2> /dev/null)" in done|skipped) continue ;; esac
    check
    turn send "$task"
  done 3< "$Q/queue.tsv"
  id=""
  m=$(measure 2> /dev/null) && printf '%s\t%s\tend\t%s\t%s\n' "$(now)" "$name" "${m%%$'\t'*}" "$LIMIT" >> "$Q/context.tsv"
  finish finished "$Q/context.tsv"
}

case "${1:-}" in
  run|wait)
    [ $# -eq 5 ] || usage
    . "$HERE/backend.sh"
    for tool in "$BACKEND" jq python3 git; do
      command -v "$tool" > /dev/null || { echo "$tool not found" >&2; exit 2; }
    done
    main "$@" ;;
  *) usage ;;
esac
