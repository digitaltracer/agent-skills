# agent-skills

Skills I use every day with Claude Code. Each one is a folder under `skills/` with a `SKILL.md`.

```sh
npx skills add digitaltracer/agent-skills   # asks which skills and which agents
```

Or copy a folder into `~/.claude/skills/`. All four are started by you (`/council`, `/commit`, `/pr`, `/triage-reviews`); the model never picks them up on its own.

## council

Runs a task past a council of coding agents in tabs you can watch: Claude, Codex and OpenCode, two to four of them, each on the model you name.

- `plan` debates a design across the agents, from a brief you approve, to a plan with evidence another agent can carry out.
- `implement` has one agent build the plan on the current branch, a commit per step.
- `review` has the agents review the branch's diff against the plan. You get the findings that checked out, and the implementer applies the ones you pick, or all of them with `--autofix`.
- `run` does all of it in order. `resume <task>` picks up an interrupted run.

```
/council plan <task> using claude with opus and codex
/council implement --plan .agents/tasks/<task>/plan.md --worktree
/council review using claude and codex
/council run <task> --autofix using claude and codex
```

Your session leads: it writes the brief, checks every claim against the code, settles disagreements and writes the results. It never writes code itself.

Needs [Herdr](https://herdr.dev) (the app, or `hc` from herdr-core), `jq`, `python3`, and the CLIs you put on the council. The scripts are called from `~/.claude/skills/council/`, so install it for Claude Code.

## commit

Conventional commits from what you staged. It scans for credentials on every commit (vendor token prefixes, private keys, connection strings, `.env` files), and `--no-verify` doesn't skip that. If the staged changes mix concerns it proposes a split. `--atomic` works from the whole working tree and makes one commit per concern after you confirm. It never pushes and never adds AI attribution.

## pr

Opens a pull request with `gh`. The description is written for people: what the change does and why, never file or function names. It picks labels the repo already has, suggests reviewers from CODEOWNERS, adds checklist items only when the diff calls for them (migrations, new env vars, docs), and shows you everything before creating it. The body template is mine; change it to your team's.

## triage-reviews

Fetches every unresolved review comment on the branch's PR, from bots and people, and checks each claim against the code before believing it. You get a table: valid, false positive, stale (fixed by a later commit) or nit, each with its proof. On approval it makes the smallest fix each finding needs. `/loop 10m /triage-reviews --fix` keeps a PR clean while bots keep posting.

## Licence

MIT, see [LICENSE](LICENSE).
