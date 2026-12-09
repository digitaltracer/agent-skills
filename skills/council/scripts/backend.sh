# Sourced by round.sh and implement.sh: prompt, wait and read over herdr or herdr-core (hc).
#
# The backend is herdr when HERDR_ENV=1, else hc when HC_TERMINAL_ID is set; COUNCIL_BACKEND
# overrides. A target is an agent name under herdr and a terminal id such as t7 under hc.
# Needs T, the wait timeout in milliseconds, set by the caller.
# be_open and be_close, used by test.sh alone, open and close an agent's tab; every other tab is
# opened by the orchestrator as the panes files say.

BACKEND="${COUNCIL_BACKEND:-}"
if [ -z "$BACKEND" ]; then
  if [ "${HERDR_ENV:-}" = 1 ]; then BACKEND=herdr
  elif [ -n "${HC_TERMINAL_ID:-}" ]; then BACKEND=hc
  else echo "not inside Herdr or a herdr-core terminal" >&2; exit 2
  fi
fi
case "$BACKEND" in
  herdr|hc) ;;
  *) echo "unknown backend $BACKEND" >&2; exit 2 ;;
esac
T_S=$(( (T + 999) / 1000 ))

hc_reason() { jq -r '(.wait // .).reason // empty' "$1" 2>/dev/null; }

# A message to the orchestrator's terminal ends an hc wait early; keep waiting through those.
hc_follow() {
  while [ "$(hc_reason "$2")" = message ]; do
    hc wait --json --timeout "$T_S" "$1" > "$2" 2>&1
  done
}

# be_prompt <target> <prompt-file> <out>: send the prompt and wait for the turn to settle.
be_prompt() {
  case "$BACKEND" in
    herdr) herdr agent prompt "$1" "$(cat "$2")" --wait --timeout "$T" > "$3" 2>&1 ;;
    hc) hc send --wait --json --timeout "$T_S" "$1" "$(cat "$2")" > "$3" 2>&1; hc_follow "$1" "$3" ;;
  esac
}

# be_wait <target> <out>: wait for the agent to settle without prompting.
be_wait() {
  case "$BACKEND" in
    herdr) herdr agent wait "$1" --timeout "$T" > "$2" 2>&1 ;;
    hc) hc wait --json --timeout "$T_S" "$1" > "$2" 2>&1; hc_follow "$1" "$2" ;;
  esac
}

# be_wait_working <target> <out>: wait up to a minute for the agent to start working again.
be_wait_working() {
  case "$BACKEND" in
    herdr) herdr agent wait "$1" --until working --timeout 60000 > "$2" 2>&1 ;;
    hc)
      local i=0
      while [ $i -lt 12 ]; do
        if [ "$(hc get "$1" 2>/dev/null | jq -r '.status.state // empty')" = working ]; then
          echo '{"reason":"status","status":"working"}' > "$2"; return 0
        fi
        sleep 5; i=$((i + 1))
      done
      echo '{"reason":"timeout"}' > "$2" ;;
  esac
}

# be_read <target> <lines> <out>: the transcript, soft wraps joined.
be_read() {
  case "$BACKEND" in
    herdr) herdr agent read "$1" --source recent-unwrapped --lines "$2" > "$3" 2>&1 ;;
    hc) hc read "$1" --lines "$2" > "$3" 2>&1 ;;
  esac
}

# be_outcome <wait-result>: settled, timeout, blocked, stalled, error:<code> or error:unparsed.
be_outcome() {
  local code="" reason="" status=""
  jq -e . "$1" > /dev/null 2>&1 || { echo "error:unparsed"; return; }
  case "$BACKEND" in
    herdr)
      code=$(jq -r '.error.code // empty' "$1")
      case "$code" in
        "") [ "$(jq -r '.result.agent.agent_status // empty' "$1")" = blocked ] && echo blocked || echo settled ;;
        timeout) echo timeout ;;
        agent_blocked|blocked) echo blocked ;;
        agent_prompt_stalled) echo stalled ;;
        *) echo "error:$code" ;;
      esac ;;
    hc)
      code=$(jq -r '.error.kind // empty' "$1")
      if [ -n "$code" ]; then
        [ "$code" = blocked ] && echo blocked || echo "error:$code"
        return
      fi
      reason=$(hc_reason "$1")
      status=$(jq -r '(.wait // .).status // empty' "$1")
      case "$reason" in
        timeout|message) echo timeout ;;
        not_started) echo stalled ;;
        exit) echo "error:exited" ;;
        status)
          case "$status" in
            blocked) echo blocked ;;
            error) echo "error:agent_error" ;;
            *) echo settled ;;
          esac ;;
        *) echo "error:${reason:-unknown}" ;;
      esac ;;
  esac
}

# be_open <name> <folder> <out-prefix> <kind> <flag>...: open a tab named council-<name> in
# <folder> with the agent running in it, and wait until it is ready. Sets BE_TAB and BE_TARGET,
# the tab id and what the other be_ functions take, and BE_STATE: ready, blocked or error:<why>.
# Call it directly, never in $(...), or the variables are lost.
be_open() {
  local name="$1" folder="$2" out="$3" kind="$4" argv space pane code; shift 4
  BE_TAB="" BE_TARGET="" BE_STATE=""
  case "$BACKEND" in
    hc)
      space=$(hc get "$HC_TERMINAL_ID" 2>/dev/null | jq -r '.labels["herdr.space"] // empty')
      [ -n "$space" ] || { BE_STATE="error:no_space"; return; }
      if [ "$kind" = codex ]; then argv=$(jq -cn '$ARGS.positional' --args -- "$kind" --no-daemon "$@")
      else argv=$(jq -cn '$ARGS.positional' --args -- "$kind" "$@"); fi
      herdr-app do tab.new --name "council-$name" --space "$space" --folder "$folder" --argv "$argv" > "$out.start.json" 2>&1
      BE_TAB=$(jq -r '.tab // empty' "$out.start.json" 2>/dev/null)
      BE_TARGET=$(jq -r '.terminal // empty' "$out.start.json" 2>/dev/null)
      [ -n "$BE_TAB" ] && [ -n "$BE_TARGET" ] || { BE_STATE="error:no_tab"; return; }
      hc wait --json --timeout 90 "$BE_TARGET" > "$out.ready.json" 2>&1 ;;
    herdr)
      herdr tab create --workspace "$HERDR_WORKSPACE_ID" --cwd "$folder" --label "council-$name" --no-focus > "$out.tab.json" 2>&1
      BE_TAB=$(jq -r '.result.tab | if type == "object" then (.tab_id // .id) else . end // empty' "$out.tab.json" 2>/dev/null)
      pane=$(jq -r '.result.root_pane | if type == "object" then (.pane_id // .id) else . end // empty' "$out.tab.json" 2>/dev/null)
      [ -n "$BE_TAB" ] && [ -n "$pane" ] || { BE_STATE="error:no_tab"; return; }
      BE_TARGET="$name"
      herdr agent start "$name" --kind "$kind" --pane "$pane" -- "$@" > "$out.ready.json" 2>&1
      code=$(jq -r '.error.code // empty' "$out.ready.json" 2>/dev/null)
      # A start that timed out has usually left the agent up without its name attached.
      if [ "$code" = timeout ]; then
        herdr agent rename "$pane" "$name" > "$out.rename.json" 2>&1
        herdr agent wait "$name" --until idle --timeout 60000 > "$out.ready.json" 2>&1
      elif [ "$code" = agent_not_ready ]; then BE_STATE=blocked; return
      fi
      herdr tab focus "$BE_TAB" > /dev/null 2>&1 ;;
  esac
  BE_STATE=$(be_outcome "$out.ready.json")
  case "$BE_STATE" in
    settled) BE_STATE=ready ;;
    timeout) BE_STATE="error:not_ready" ;;
  esac
}

# be_close <tab>: close an agent's tab, which ends the agent.
be_close() {
  case "$BACKEND" in
    hc) herdr-app do tab.close --id "$1" > /dev/null 2>&1 ;;
    herdr) herdr tab close "$1" > /dev/null 2>&1 ;;
  esac
}
