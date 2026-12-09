#!/usr/bin/env bash
# SessionStart hook, matcher compact: prints the council state file of the task this
# session is orchestrating, so the handoff it wrote to itself comes back with the summary.
#
# Reads the hook's JSON on stdin (session_id, cwd). Looks in .agents/tasks/*/state.md under
# CLAUDE_PROJECT_DIR and under cwd for a file with the lines `session: <this session's id>`
# and `status: active`. Prints nothing, and exits 0, in every other session.
set -u

command -v jq > /dev/null || exit 0
input=$(cat)
sid=$(printf '%s' "$input" | jq -r '.session_id // empty' 2> /dev/null)
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2> /dev/null)
[ -n "$sid" ] || exit 0

seen=""
for root in "${CLAUDE_PROJECT_DIR:-}" "$cwd"; do
  [ -n "$root" ] && [ -d "$root/.agents/tasks" ] || continue
  for f in "$root"/.agents/tasks/*/state.md; do
    [ -f "$f" ] || continue
    case "$seen" in *"|$f|"*) continue ;; esac
    seen="$seen|$f|"
    grep -qx "session: $sid" "$f" && grep -qx 'status: active' "$f" || continue
    printf 'Council state file %s, which this session wrote before its context was compacted. Before any other action, read the files it lists under "Read again", then check its next action against the files on disk.\n\n' "$f"
    cat "$f"
    printf '\n'
  done
done
exit 0
