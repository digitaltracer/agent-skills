#!/usr/bin/env bash
# Runs a test list with one tester per test: opens a tester in its own tab, sends it one test
# through implement.sh, files its report, closes the tab, and goes on to the next test.
#
#   test.sh run <test-dir> <scratch-dir> <name-prefix> <folder> claude <flag>...
#       The flags start each tester, as panes.md lists them. One of them must be exactly
#       {SESSION}; it becomes that tester's new session id. Testers are Claude only.
#
# The orchestrator writes into <test-dir>:
#   brief.md    the testers' standing instructions
#   tests.tsv   one test per line, <id><TAB><what to test>, and a third field `gate` on a
#               test that ends the run when it does not pass; ids use letters, digits, . _ -
#   repos       optional, one checkout per line; a tester must leave the HEAD and the tracked
#               files of each as they were
# The script writes <id>/ for each test: the queue folder implement.sh keeps, with the report
# at <id>/<id>/report.md, plus agent (the tester in use: name, target, tab, session) and
# result (pass, fail, not-runnable, deferred, unstated, blocked or error). A test with a
# result is passed over; the orchestrator may write `skipped` there itself. It also writes
# results.md (every report, under a heading per test), progress.tsv (time, id, outcome,
# result, tester, tab) and status: an outcome, the test it concerns and a file to read.
# Outcomes:
#   finished     every test has a result
#   gate         a gate test ended in anything but pass; delete its result file to run it again
#   blocked      a tester is at a dialog; its tab stays open. Run again once the user has
#                answered it: the script goes on with that tester
#   wrote        a tester moved a HEAD or changed tracked files; its tab stays open
#   error:<why>  a tester could not be started
# A tester that died, timed out or gave no report is replaced once by a fresh one; after the
# second the test gets the result error and the run goes on.
#
# Env: as implement.sh; COUNCIL_IMPLEMENT_CAP_MIN caps each test.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
T="${COUNCIL_TIMEOUT_MS:-540000}"
D="" S="" W="" prefix="" folder="" id="" what=""
flags=()

usage() { sed -n '2,31p' "$0" >&2; exit 2; }

now() { date -u +%FT%TZ; }

finish() {
  printf '%s\t%s\t%s\n' "$1" "${id:--}" "$2" > "$D/status"
  cat "$D/status"; exit 0
}

# HEAD and a hash of the tracked changes, per checkout in repos.
fingerprint() {
  local r
  [ -f "$D/repos" ] || return 0
  while read -r r; do
    [ -n "$r" ] || continue
    git -C "$r" rev-parse HEAD < /dev/null 2> /dev/null
    git -C "$r" diff HEAD < /dev/null 2> /dev/null | shasum
  done < "$D/repos"
}

# log_result <outcome> <result> <tester> <tab>: the test's result, its line of progress, its report.
log_result() {
  local d="$D/$id" report="$D/$id/$id/report.md"
  printf '%s\n' "$2" > "$d/result"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(now)" "$id" "$1" "$2" "$3" "$4" >> "$D/progress.tsv"
  {
    printf '\n## %s: %s\n\nResult: %s. Tester %s, %s.\n\n' "$id" "$what" "$2" "$3" "$(now)"
    if [ -s "$report" ]; then sed '1d;$d' "$report"; else printf 'No report. Outcome: %s. See %s.\n' "$1" "$d"; fi
  } >> "$D/results.md"
}

run_test() {
  local d="$D/$id" gate="$1" name target tab sid mode spec out result before attempt f
  local argv=()
  mkdir -p "$d"
  cp "$D/brief.md" "$d/brief.md"
  printf '%s\t%s\n' "$id" "$what" > "$d/queue.tsv"
  # No result but a finished turn: the result was deleted to run the test again.
  [ "$(cat "$d/$id/status" 2> /dev/null)" = done ] && rm -f "$d/$id/status"
  while :; do
    before=$(fingerprint)
    if [ -s "$d/agent" ]; then
      # A tester left open by an earlier run: at a dialog the user has since answered, or idle.
      IFS=$'\t' read -r name target tab sid < "$d/agent"
      mode=run; [ -s "$d/current" ] && mode=wait
    else
      attempt=$(( $(cat "$d/attempts" 2> /dev/null || echo 0) + 1 )); echo "$attempt" > "$d/attempts"
      name="$prefix-$id"; [ "$attempt" -gt 1 ] && name="$name-$attempt"
      sid=$(uuidgen | tr 'A-Z' 'a-z')
      argv=()
      for f in "${flags[@]}"; do [ "$f" = '{SESSION}' ] && f="$sid"; argv+=("$f"); done
      be_open "$name" "$folder" "$W/$name" claude "${argv[@]}"
      target="$BE_TARGET"; tab="$BE_TAB"
      [ -n "$tab" ] && printf '%s\t%s\t%s\t%s\n' "$name" "$target" "$tab" "$sid" > "$d/agent"
      case "$BE_STATE" in
        ready) ;;
        blocked) finish blocked "$W/$name.ready.json" ;;
        *) finish "${BE_STATE:-error:start}" "$W/$name.ready.json" ;;
      esac
      mode=run
    fi
    spec="$name"; [ "$BACKEND" = hc ] && spec="$name=$target"
    "$HERE/implement.sh" "$mode" "$d" "$S" "$spec" "claude:$sid" > "$W/$name.implement.out" 2>&1
    out=$(cut -f1 "$d/status" 2> /dev/null); out="${out:-error:no_status}"
    if [ "$(fingerprint)" != "$before" ]; then
      printf '%s\t%s\twrote\t-\t%s\t%s\n' "$(now)" "$id" "$name" "$tab" >> "$D/progress.tsv"
      finish wrote "$d/transcripts/$name.txt"
    fi
    case "$out" in
      finished)
        result=$(grep -Eio 'RESULT:[^[:alnum:]]*(pass|fail|not-runnable|deferred)' "$d/$id/report.md" 2> /dev/null | tail -n 1 | sed -E 's/.*[^[:alnum:]-]//' | tr 'A-Z' 'a-z')
        log_result "$out" "${result:-unstated}" "$name" "$tab"
        be_close "$tab"; rm -f "$d/agent"
        [ "$gate" = gate ] && [ "${result:-unstated}" != pass ] && finish gate "$d/$id/report.md"
        return ;;
      stopped)
        log_result "$out" blocked "$name" "$tab"
        be_close "$tab"; rm -f "$d/agent"
        [ "$gate" = gate ] && finish gate "$d/$id/report.md"
        return ;;
      blocked) finish blocked "$d/status" ;;
      *)
        be_close "$tab"; rm -f "$d/agent" "$d/current"
        if [ "$(cat "$d/attempts")" -ge 2 ]; then log_result "$out" error "$name" "$tab"; return; fi ;;
    esac
  done
}

main() {
  local gate
  D="$(cd "$1" 2> /dev/null && pwd)" || { echo "no test folder at $1" >&2; exit 2; }
  S="$2"; prefix="$3"; folder="$4"
  [ "$5" = claude ] || { echo "testers are claude only" >&2; exit 2; }
  shift 5; flags=("$@")
  printf '%s\n' "${flags[@]}" | grep -qx '{SESSION}' || { echo "no {SESSION} among the flags" >&2; exit 2; }
  [ -f "$D/brief.md" ] || { echo "no brief at $D/brief.md" >&2; exit 2; }
  [ -s "$D/tests.tsv" ] || { echo "no tests at $D/tests.tsv" >&2; exit 2; }
  if grep -v '^$' "$D/tests.tsv" | grep -Evq $'^[A-Za-z0-9._-]+\t[^\t]+(\tgate)?$'; then
    echo "tests.tsv: every line is <id><TAB><what to test>[<TAB>gate]" >&2; exit 2
  fi
  [ -d "$folder" ] || { echo "no folder at $folder" >&2; exit 2; }
  W="$S/$(basename "$D")"
  mkdir -p "$W"
  rm -f "$D/status"
  [ -f "$D/results.md" ] || printf '# Results\n' > "$D/results.md"
  while IFS=$'\t' read -r id what gate <&3; do
    [ -n "$id" ] || continue
    [ -s "$D/$id/result" ] && continue
    run_test "${gate:-}"
  done 3< "$D/tests.tsv"
  id=""
  finish finished "$D/progress.tsv"
}

case "${1:-}" in
  run)
    [ $# -ge 7 ] || usage
    . "$HERE/backend.sh"
    for tool in "$BACKEND" jq python3 git uuidgen shasum; do
      command -v "$tool" > /dev/null || { echo "$tool not found" >&2; exit 2; }
    done
    shift; main "$@" ;;
  *) usage ;;
esac
