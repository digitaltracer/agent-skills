# Panes under herdr-core (hc)

Read this after `panes.md` when the backend is hc. Two tools are involved and neither is the older `herdr` CLI: `herdr-app` opens the tabs the user sees, and `hc` prompts, waits on and reads the terminals inside them. The installed binaries are the authority for syntax: run `hc --skill`, `herdr-app --skill` and `herdr-app commands` if the hc skill is not in context. Run no `herdr` command.

## Opening the tabs

A tab is opened with its agent already running in it; there is no separate start step. Take the space, and your own tab for later, from your terminal's labels:

```bash
SPACE=$(hc get "$HC_TERMINAL_ID" | jq -r '.labels["herdr.space"] // empty')
MYTAB=$(hc get "$HC_TERMINAL_ID" | jq -r '.labels["herdr.tab"] // empty')
```

An empty `SPACE` means this terminal is not shown in a Herdr window: stop and tell the user. Then, per agent, with the flags from `panes.md`:

```bash
ARGV=$(jq -cn '$ARGS.positional' --args -- claude --model <model> --permission-mode auto ...)
herdr-app do tab.new --name "council-<name>" --space "$SPACE" --folder "<primary repo>" --argv "$ARGV" > "$S/start-<name>.json"
```

- Build `--argv` with `jq` as above, one argument per word, so quoting cannot break it. The `--` after `--args` is required, or `jq` takes the CLI's flags as its own. Check that `$ARGV` is a non-empty array before opening the tab: an empty one opens a bare shell.
- Codex needs `--no-daemon` first, for debaters and the implementer alike: `codex --no-daemon -m <model> ...`. Without it Codex's commands run outside the terminal.
- OpenCode gets its config through `env`: `--args -- env "OPENCODE_CONFIG_CONTENT=$(cat "$S/opencode-config.json")" opencode --standalone`.
- Never use `hc run --bg` for a council agent: that starts a hidden terminal, not a tab. Never pass `--task`; prompts go through the scripts.

The result is `{space, tab, terminal}`. The terminal id, such as `t7`, is the agent's address for every `hc` command and for the scripts; the agent has no hc name. Record name, terminal and tab for each agent in the roster at the top of `$D/record.md`. Tab names must be unique, so check `herdr-app ls` for an existing `council-<name>` first; tabs from an earlier run may still be open.

## Reading the start results

Wait for each agent to report idle, concurrently, as background jobs:

```bash
hc wait <terminal> --json --timeout 60 > "$S/ready-<name>.json"
```

- `reason: status` with `status: idle`: the agent is ready.
- `status: blocked`: a startup dialog, such as trusting the folder or a login. Read it with `hc read <terminal>`, tell the user, and wait for them to answer in the tab. Never answer it.
- `reason: timeout` with no status: the CLI never reported. Read the screen with `hc read <terminal>` for the cause, such as an unknown model; a tab whose CLI exited falls back to a shell. Report it; that agent is out.

Every new tab takes the focus. Once all are open, show the first agent's tab with `herdr-app do tab.select --id <tab id>` so the user can watch; they switch tabs to follow the others. For the implementer, leave its tab shown.

## Prompts

`hc` wraps every prompt in `<hc from="<your terminal>">`, and agents are taught to read such messages as reports from another agent, not as tasks. So under hc every prompt, in every round and turn, opens with one more sentence: that the council orchestrator in terminal `$HC_TERMINAL_ID` opened this tab for the user, that its messages are this agent's tasks, and that the agent answers in its own pane and never with `hc send`.

## Scripts and inspection

The scripts take each agent as `<name>=<terminal>`: `round.sh run "$D/<stage>" "$S" <N> api-a1=t7 api-a2=t8`, and `implement.sh run "$D/implement" "$S" api-impl=t9`. The name goes into markers and file names, the terminal is where the prompt is sent.

Inspect an agent with `hc get <terminal>` and `hc read <terminal> --lines 120`. While an agent is working or blocked, `hc read` returns only the visible screen. An agent is alive for `resume` when `hc get <terminal>` shows `state: live` and a status from the right app; a live terminal with no status is a shell whose agent exited.

`test.sh` opens and closes its testers' tabs itself, with the same commands. A tester's name, terminal, tab and session id are in `$D/test/<id>/agent` while its tab is open.

Never use `hc send --force` or `hc keys` on an agent: both can answer a dialog that is the user's to answer.

## Closing an implementer's tab

Only an implementer's tab, and only where `implement.md` or `review.md` says to:

```bash
herdr-app do tab.close --id <tab id>
```

Always pass `--id`, from the roster; without it the command closes the tab that is showing. Never pass `--confirmed`: the app asks first only when the tab is the last in its space, which an implementer's never is, so a question here means the id is wrong. Closing the tab ends its terminal. Check with `hc get <terminal>` that it is no longer live before the next implementer starts.

## Worktree

With `--worktree`, create the worktree with git, as a sibling of the primary repo on a new branch from HEAD named after the task:

```bash
git -C "<primary repo>" worktree add -b "<task>" "<primary repo>-<task>" HEAD
```

If the folder or the branch exists, append `-2`, `-3` and so on; never reuse or remove one.
