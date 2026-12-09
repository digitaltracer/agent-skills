# Panes

Read this at Phase 1, and when the implementer or the testers start. It holds what is the same on both backends: the roles, what agents may read, and each CLI's flags. Then read the backend's file for the commands that open tabs and start agents: `panes-herdr.md` under herdr, `panes-hc.md` under herdr-core. Never pass `--dangerously-skip-permissions`, `--dangerously-bypass-approvals-and-sandbox` or `bypassPermissions`: auto mode is the ceiling. Only the kinds below, in the roles below. Their controls are verified; others are not, and a prompt alone keeps no agent out of the tree.

## Roles

- **Debaters and reviewers** read and run commands that leave the tree as it is. Claude runs in auto mode with its edit tools and git write commands disallowed. Codex runs in its read-only sandbox with approvals off. OpenCode runs its plan agent under the read-only config below, which also denies it a shell.
- **The implementer** writes. Claude runs in auto mode; Codex runs with `--approve-for-me`, which routes approvals through automatic review inside the workspace-write sandbox. Both get each extra repo as a writable directory. Pushing is disallowed on the command line where the CLI allows it, and forbidden in the prompt everywhere.
- **The tester** runs tests and changes nothing. It is Claude only, in auto mode, with its edit tools, git write commands and cluster-changing commands disallowed, and with the user's MCP servers left on, since tests need a browser or a database. MCP tools are not filtered: what a tester may do through them is in its standing instructions and nowhere else. The test script checks after every test that no HEAD moved and no tracked file changed.

Read-only is not secret-safe: an agent can open a credentials file and send its contents to its provider. The settings file below makes Claude refuse env files, and the `read` rules in OpenCode's config do the same for OpenCode; both cover the read tool only. Codex has no path rules and no CLI filters grep output, so the prompt's ban on secret and ignored files is the only control there.

## What the agents may read

The primary repo, which is their working directory; each extra repo; and `$D`, the task folder, which holds `$S` and with it the diffs. Claude reads without prompting only inside its working directories, so each of the others is added with `--add-dir`. OpenCode needs an `external_directory` entry for each. Codex reads anywhere. `$D` is inside the primary checkout unless the stage runs in a worktree; then grant it like an extra repo. Nothing else outside the repos. Agents never need anything from you that is not a file: what they must see that is not in a repo, you write to `$S` and they read.

## One tab per agent

One tab per agent, in roster order, so each has a full pane to itself; each implementer gets its own tab too, and it is closed once its work is checked, before the next one opens. Each tester gets its own tab as well, opened and closed by `scripts/test.sh`. Each tab starts in the primary repo and is named `council-<name>` so the user can tell them apart. The backend file has the command.

## Flags for debaters and reviewers

Drop the model flag when the roster gave none. Write Claude's settings file first:

```json
{"permissions":{"deny":["Read(*.env)","Read(.env.*)","Read(.envrc)","Read(!.env.example)"]}}
```

to `$D/claude-permissions.json`, not to `$S`: the tabs outlive scratch. Then:

```
claude   --model <model> --permission-mode auto --strict-mcp-config --disallowedTools "Edit,Write,NotebookEdit,Bash(git commit:*),Bash(git push:*),Bash(git checkout:*),Bash(git switch:*),Bash(git reset:*),Bash(git stash:*),Bash(git rebase:*)" --add-dir <extra repo> --settings "$D/claude-permissions.json"
codex    -m <model> -s read-only -a never
opencode --standalone
```

OpenCode takes no model or agent flag. Its model, its plan agent and its read-only rules all come from the `OPENCODE_CONFIG_CONTENT` environment variable, and only with `--standalone`: without it OpenCode attaches to its shared background service, which never sees the variable. Write this to `$S/opencode-config.json`, on one line, with one `external_directory` entry per extra repo by its real path, and without the `model` key when the roster gave none:

```json
{"default_agent":"plan","model":"<provider/model>","permission":{"*":"deny","read":{"*":"allow","*.env":"deny","*.env.*":"deny","*.envrc":"deny","*.env.example":"allow"},"glob":"allow","grep":"allow","list":"allow","external_directory":{"*":"deny","<extra repo>/**":"allow"}}}
```

OpenCode's start screen does not show the agent, so after its first answer read the pane and confirm the footer names Plan and the model; an agent on Build is out of the stage.

## Flags for the implementer

```
claude --model <model> --session-id <uuid> --permission-mode auto --strict-mcp-config --disallowedTools "Bash(git push:*)" --add-dir <extra repo> --settings "$D/claude-permissions.json"
codex  -m <model> --approve-for-me --add-dir <extra repo>
```

The session id is a new lowercase UUID per implementer, from `uuidgen | tr 'A-Z' 'a-z'`. It names Claude's session log, where `scripts/implement.sh` reads the agent's context size. Codex takes no id; the script finds its log by the agent's name.

With `--worktree`, the tab's folder and the primary repo are the worktree.

## Flags for the tester

`scripts/test.sh` opens each tester itself. It takes these after the word `claude`:

```
--model <model> --session-id {SESSION} --permission-mode auto --disallowedTools "Edit,Write,NotebookEdit,Bash(git commit:*),Bash(git push:*),Bash(git checkout:*),Bash(git switch:*),Bash(git reset:*),Bash(git stash:*),Bash(git rebase:*),Bash(kubectl apply:*),Bash(kubectl create:*),Bash(kubectl replace:*),Bash(kubectl delete:*),Bash(kubectl edit:*),Bash(kubectl patch:*),Bash(kubectl scale:*),Bash(kubectl rollout:*),Bash(kubectl exec:*)" --add-dir <extra repo> --settings "$D/claude-permissions.json"
```

`{SESSION}` is written as it stands: the script puts each tester's new session id there. There is no `--strict-mcp-config`, so the tester has the MCP servers the user has configured; when the tests need none of them, add it. Add a `Bash(<command>:*)` entry for any other command in this environment that changes what the tests run against, such as a deploy tool.
