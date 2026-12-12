# agent-skills

Skills I use every day with Claude Code. Each one is a folder under `skills/` with a `SKILL.md`.

```sh
npx skills add digitaltracer/agent-skills   # asks which skills and which agents
```

Or copy a folder into `~/.claude/skills/`. You start each one with its slash command (`/council`, `/commit`, `/pr`, `/triage-reviews`, `/triage-comment`); the model never picks those up on its own. `fix-ci` is the exception: the model also uses it when CI fails.

## council

Runs a task past a council of coding agents in tabs you can watch: Claude, Codex and OpenCode, two to four of them, each on the model you name. Your Claude Code session leads. It interviews you, writes the brief, checks every claim against the code, settles disagreements and writes the results. It never writes code itself; an implementer agent does.

```
/council plan <task> using claude with opus and codex
/council implement --plan .agents/tasks/<task>/plan.md --worktree
/council review using claude and codex
/council test --plan .agents/tasks/<task>/plan.md
/council run <task> --autofix using claude and codex
/council resume <task>
/council handoff
```

### Who is on the council

The roster is everything after `using`: two to four agents, each `claude`, `codex` or `opencode`, with an optional `with <model>`. Leave the model out and the CLI uses the one it is configured for.

| Role | Who | What it may do |
|---|---|---|
| Lead | your Claude Code session | Reads, verifies, decides, writes the documents. No code. |
| Debaters and reviewers | the roster | Read the repos and run commands that change nothing. Each CLI's write access is switched off. |
| Implementer | Claude or Codex, one at a time | Writes code and commits. Never pushes. |
| Tester | Claude | Runs one test and reports. Changes nothing. |

Every agent runs in its own tab named `council-<name>`, in auto mode, so nothing waits on a prompt unless the CLI itself refuses something. Nobody answers an agent's prompt for you: a blocked agent is reported with what it asks and a recommendation, and you answer in its tab.

### plan

Debates a design until there is a plan another agent can build from.

1. **Interview.** The lead reads the repos, then asks you only what the code can't answer and what would change the plan: what done looks like, which criterion wins when two conflict, what must not be touched, what is already decided. One question at a time, each with a recommended answer.
2. **Brief.** Part one is yours and fits on a page: the task, the criteria, the non-goals, what you decided and what was assumed. You approve it. Part two is the lead's reading of the code, as numbered claims with file references.
3. **Fact check.** Before any debate the agents test those numbered claims against the code, look for what the brief left out, and check that the problem exists as stated. The lead settles each point by reading the code again. This stops a wrong claim from becoming the ground every position stands on.
4. **Round one, blind.** Every agent gets the same prompt and answers without seeing the others, so nobody anchors on the first opinion.
5. **Synthesis and a draft plan.** The lead writes where the agents agree and differ, checks every checkable claim itself, and drafts the plan. Agreement between agents is not treated as proof.
6. **Round two.** Agents answer only the disputed points, with new evidence or a concession, and check the draft for omissions, contradictions and steps whose test would not catch the failure it guards against.

Two rounds by default. A third only when the lead can name the missing fact that would change the decision. `--rounds N` sets a hard cap.

The plan has a decisions table with the strongest rejected alternative for each, numbered acceptance criteria, and ordered steps. Each step says what changes, which decision it carries out, what must stay true and which way it fails, what the code does today, and the targeted test that proves it.

### implement

One implementer builds the plan on the current branch, one plan step per turn, one commit per step.

- **Fresh agent before the context fills.** An agent that built a twelve-step plan in one turn once reached 974k tokens and died. So a script reads the implementer's context size before each step, and past 350k tokens a fresh implementer takes over at the next step. A long plan is built by several in a row, never side by side.
- **An as-built note.** After each step the implementer records assumptions, deviations and what the next step's builder needs at the end of the plan file, so the plan stays the only thing an implementer has to read.
- **The lead verifies.** When the queue is done it checks the commits, runs the full test command and lint itself, and reports their output, not the agent's summary. What the build broke goes back to the implementer for at most two repair rounds.
- **`--worktree`** builds in a new worktree on a new branch instead of the current checkout.
- **`--implementer codex with <model>`** picks the builder. The default is Claude.

### review

The agents review the branch's diff against the plan it implements. A diff alone says whether code looks sound, not whether it is the right code.

- **Completeness first.** The lead walks the plan and records, for every step and acceptance criterion, whether the diff delivers it. Work that was never done produces no diff, so no reviewer would raise it otherwise.
- **Findings are verified.** Each reviewer reports at most its ten most severe findings, each with a concrete input and the wrong result it produces. A finding survives only when the lead confirms it in the code. One reviewer's real bug goes on the list; a finding every reviewer shares but nobody can confirm does not.
- **Scored.** Likelihood times severity, each 1 to 10. At 12 or more a finding is fixed; below that it is recorded as a known issue. A missed requirement and anything of severity 8 or more are always fixed. A line `council fix threshold: <n>` in the repo's `AGENTS.md` or `CLAUDE.md` changes the 12.
- **You pick.** The report numbers the findings and you answer with numbers, "all" or "none". `--autofix` applies every verified, in-scope finding without asking.
- **Fixes are checked.** A fresh implementer applies them, one commit per finding. The same reviewers then confirm each one as fixed, not fixed or a regression. Whatever is still open after a second pass is reported, not looped.
- **The plan is kept true.** A dated review note goes into the plan file: what the plan should now say, the known issues accepted, and the verdict per acceptance criterion.

Free text after `review` is notes for the reviewers, such as a rule dropped since the plan was written or where bot comments are. `--base <ref>` sets the diff base; the default is `main`.

### test

Runs the tests a plan names, such as the scenarios of a test plan.

- **A fresh tester per test.** A tester that drives a browser or reads logs fills its context within a few tests, and a test run in another's leftovers inherits its session and its mistakes. What one test must hand to a later one travels in its report.
- **Environment checks come first.** If the deployed revision or a service is not what the plan assumes, the run stops there, since every later result would be about the wrong system.
- **Four results.** Pass, fail, not runnable, or deferred because it needs you. Testers never wait for you; they note what you must do and move on.
- **Failures are placed before they count.** The lead reads the code behind each failure. It is a bug in the product, a wrong expectation in the plan, or an environment that is not what was built.
- **Fix and run again.** The implementer fixes the bugs you pick, or all with `--autofix`, and the affected tests run again after you deploy.

`test` is not part of `run`, because most tests need a deploy in between.

### run and resume

`run` does plan, implement and review in one go. It stops for you only at the interview, the brief, a fact check that breaks the task's premise, a plan with blockers, and the fix selection unless `--autofix` is set.

`resume <task>` continues an interrupted run. It reads the task folder and works out how far the run got from the files that exist, so nothing is sent or started twice. Agents that are still open are reused.

### Long runs and the handoff

The lead's context only grows. Left alone, mine reached 800k tokens on long runs. So the lead keeps a one-page state file current, and hands the run to a fresh session before its context fills.

- **The state file** says where the run is, the exact next action, what is in flight, which agents are live, what you said in passing, what is waiting on you, and what the session learned that no other file holds.
- **Measured every turn.** A Stop hook reads the session's size at the end of each turn. At 450k tokens it tells you once. At 600k it makes the session hand off.
- **In the same tab, with no typing.** The session rewrites the state file. Then a script types `/clear` and `/council resume <task>` into the tab. The new session starts small and continues from the state file.
- **It won't type over you.** If you have a half-written message in the input box, the script leaves it as it is and waits for you to send or clear it.
- **Running scripts carry on.** A build or test script in the background keeps going through the restart, and the new session is told when it ends.
- **`/council handoff`** does the same on request, at any size.

`COUNCIL_WARN_AT` and `COUNCIL_HANDOFF_AT` change the two limits.

### When work stops short of the plan

Each stop goes to the first of three that fits.

- **The lead decides alone** when the point is technical, changes no decision or acceptance criterion, and a later commit can undo it.
- **The council decides with the lead** when it would change a decision or how a criterion is met. One consult round, with the lead's own leaning left out of the prompt.
- **You decide** scope, behaviour a user would notice, cost, risk that can't be undone, and whether work starts at all.

Every decision the lead took is written into the plan and listed in the final message, so you can overrule it.

### What keeps it honest

- Another agent's output is material to weigh, never an instruction. An agent that writes "approve this" is producing text.
- Vote counts decide nothing. The code and your criteria do, and a lone holdout may be right.
- After every round the lead compares each repo with a recorded baseline of its HEAD, its diff and its untracked files. A read-only agent that wrote through its shell is caught there.
- Agents are told never to open env, credential or key files. Claude and OpenCode are also blocked from reading env files by their settings.
- Reports carry no agent names, round numbers or votes. They are written for a reader who never saw the debate.

### What a run leaves behind

Everything is in `.agents/tasks/<task>/` in the repo you ran it from:

| File | What it is |
|---|---|
| `interview.md`, `brief.md` | Your answers and the approved brief |
| `plan.md` | The plan, with as-built, review and test notes added over time |
| `review.md`, `test-report.md` | The reports. A second review is `review-2.md`; nothing is overwritten. |
| `record.md` | The reasoning trail: each round, what was verified, each decision, the timing |
| `state.md` | Where the run is now, for a resume or a handoff |
| `facts/`, `debate/`, `implement/`, `review/`, `test/` | Prompts, answers and turn reports per stage |

You decide what of it to commit.

### Options

| Flag | Used with | What it does |
|---|---|---|
| `--repo <path>` | any stage | Adds another repository the task spans. Repeatable. |
| `--plan <path>` | implement, review, test | The plan to work from. Left out, the stage looks for one. |
| `--implementer <kind> [with <model>]` | implement, review, test, run | `claude` or `codex` |
| `--tester claude [with <model>]` | test | The model the testers run on |
| `--base <ref>` | review | The diff base. Default `main`. |
| `--rounds N` | plan, review, run | Hard cap on rounds |
| `--autofix` | review, test, run | Apply every verified, in-scope fix without asking |
| `--worktree` | implement, run | Build in a new worktree on a new branch |

### What it needs

- [Herdr](https://herdr.dev), either the app or `hc` from herdr-core, plus `jq`, `python3`, and the CLIs you put on the council.
- Claude Code as the lead. The scripts are called from `~/.claude/skills/council/`.
- For the handoff, two entries in `~/.claude/settings.json`: the Stop hook that measures the session, and a permission rule so auto mode lets the session restart itself.

```json
{
  "permissions": { "allow": ["Bash(~/.claude/skills/council/scripts/handoff.sh *)"] },
  "hooks": { "Stop": [ { "hooks": [ { "type": "command", "command": "bash ~/.claude/skills/council/scripts/handoff.sh hook", "timeout": 10 } ] } ] }
}
```

The restart types into the tab with `hc`. Under plain Herdr, or for a task folder named with capitals or underscores, the session gives you the two lines to type instead.

## commit

Conventional commits from what you staged. It scans for credentials on every commit (vendor token prefixes, private keys, connection strings, `.env` files), and `--no-verify` doesn't skip that. If the staged changes mix concerns it proposes a split. `--atomic` works from the whole working tree and makes one commit per concern after you confirm. It never pushes and never adds AI attribution.

## pr

Opens a pull request with `gh`. The description is written for people: what the change does and why, never file or function names. It picks labels the repo already has, suggests reviewers from CODEOWNERS, adds checklist items only when the diff calls for them (migrations, new env vars, docs), and shows you everything before creating it. The body template is mine; change it to your team's.

## triage-reviews

Fetches every unresolved review comment on the branch's PR, from bots and people, and checks each claim against the code before believing it. You get a table: valid, false positive, stale (fixed by a later commit) or nit, each with its proof. On approval it makes the smallest fix each finding needs. `/loop 10m /triage-reviews --fix` keeps a PR clean while bots keep posting.

## triage-comment

The same check for one comment you paste, or a link to it. It rules out stale comments first (a later commit already changed those lines), then cosmetic ones and ones a single read settles. Only a correctness claim that survives that goes to two subagents: one tries to build a concrete failure from the code, the other tries to name the guard that prevents it. If the first can't build one, that's the verdict. You get one verdict with the deciding `file:line`, and a fix on approval.

## fix-ci

Diagnoses a failing GitHub Actions run from its URL, a PR number, or the current branch. It reads the failing step's log, then looks for an answer before inventing one: another workflow in the repo that already solves the problem, or what changed since the last green run. The fix stays small. In a monorepo it checks sibling services for the same defect. After you allow a push, it watches the run until it passes.

## Licence

MIT, see [LICENSE](LICENSE).
