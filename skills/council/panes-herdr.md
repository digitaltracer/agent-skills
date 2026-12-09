# Panes under herdr

Read this after `panes.md` when the backend is herdr. Command syntax and safety rules come from the herdr skill; if it is not in context, run `herdr --skill`. The flags after `--` in each start command are the ones `panes.md` lists.

## Opening the tabs

Take the workspace from `$HERDR_WORKSPACE_ID`. Read every id from the JSON response; `tab create` returns `.result.tab` and `.result.root_pane`, and the agent runs in that root pane. An OpenCode agent's tab also carries its config:

```bash
herdr tab create --workspace "$HERDR_WORKSPACE_ID" --cwd "<primary repo>" --label "council-<name>" --no-focus
herdr tab create --workspace "$HERDR_WORKSPACE_ID" --cwd "<primary repo>" --label "council-<name>" --no-focus \
  --env "OPENCODE_CONFIG_CONTENT=$(cat "$S/opencode-config.json")"
```

Agent names must be unique among live agents, so check `herdr agent list` first.

## Starting the agents

```bash
herdr agent start <name> --kind claude   --pane <pane> -- <claude flags>
herdr agent start <name> --kind codex    --pane <pane> -- <codex flags>
herdr agent start <name> --kind opencode --pane <pane> -- --standalone
```

## Reading the start results

Each start blocks until its agent is ready, up to 30 seconds, so run the starts as concurrent background jobs writing to `$S/start-<name>.json`, then `wait`. Read each result:

- Success: the agent is ready under its name.
- `timeout`: common, and usually the agent is up but Herdr did not classify it ready in time. The name was not attached. Run `herdr agent list` and look for an agent whose `pane_id` is this tab's root pane. If present, attach the name with `herdr agent rename <pane id> <name>` and wait with `herdr agent wait <name> --until idle --timeout 60000`. If no agent appears in the pane within a minute, read the pane with `herdr pane read <pane id> --source recent-unwrapped --lines 60` for the cause, such as an unknown model or a login prompt, and report it; that agent is out.
- `agent_not_ready`: the name is attached but the agent is blocked during startup. Inspect, and wait for idle before prompting.

Focus the first agent's tab with `herdr tab focus <tab id>` so the user can watch; they switch tabs to follow the others. For the implementer, focus its tab.

## Scripts and inspection

The scripts take each agent by its name: `round.sh run "$D/<stage>" "$S" <N> <name>...`. Inspect an agent with `herdr agent get <name>` and `herdr agent read <name> --source recent-unwrapped --lines 120`. An agent is alive for `resume` when `herdr agent list` shows its name. `test.sh` opens and closes its testers' tabs itself, with the same commands; a tester's name, tab and session id are in `$D/test/<id>/agent` while its tab is open.

## Closing an implementer's tab

Only an implementer's tab, and only where `implement.md` or `review.md` says to: `herdr tab close <tab id>`, with the id from the roster. Check with `herdr agent list` that its name is gone before the next implementer starts.

## Worktree

With `--worktree`, create a Herdr worktree on a new branch from HEAD named after the task, using `herdr worktree` with the syntax from the herdr skill.
