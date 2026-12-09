# Implement stage

Read this at preflight of `implement`, or when `run` reaches its implementation stage. One agent at a time builds the plan in its own tab, one plan step per turn. A script sends it the steps and reads its context size before each one. When that passes the limit, this session checks what the agent built, closes its tab and starts a fresh agent on the steps that remain. This session never builds. Stage files live under `$D/implement/`.

## Why one step per turn

An implementer's context only grows. One that built a twelve-step plan in a single turn reached 974k tokens of a 1M window and died with "Prompt is too long"; Claude Code had not compacted once. Nothing can clear an agent from outside, since `/clear` sent as a prompt arrives as text. So each step is its own turn, which leaves the agent idle with its work committed at every step boundary, and the agent is replaced there before it gets large. Steps have cost between 5k and 270k tokens, so the size is read from the CLI's session log after each turn and never estimated from the plan.

## Preflight additions

- Resolve the plan. In `run` it is the plan just written. Otherwise `--plan <path>` when given, else the discovery in `review.md` under "Resolve the plan first". It must have Implementation plan and Testing strategy sections; an older decision-only record is not a plan, so say so and stop.
- Every repo the plan names must be present as the primary repo or a `--repo`. Compare the revision in the plan's Current behaviour with HEAD in each; a difference is not a blocker, but it goes into the brief as a fact for the agent to check against.
- Read the plan's Constraints and open questions. A step is blocked when a blocker names it, or when its Depends on line points at a blocked step; every other step is ready. With no blockers, proceed. Otherwise ask the user once, in one message: each blocker, the steps it holds up, and your recommendation. They resolve the blockers or say "ready steps only". Write their answers into the plan as a dated `## Decisions before implementation (<date>)` note before the first implementer starts, so the plan stays its only input. In `run` this is the one pause between plan and implementation, taken only when the plan stage could not settle something.
- The index must be empty in every repo: `git diff --cached --quiet` succeeds. Unstaged and untracked work may stay, but anything staged would ride into the agent's commits, since `git commit` takes the whole index; ask the user to commit or unstage it first.
- Record the branch and HEAD of every repo in `$D/implement/before.md`, with any uncommitted changes listed from `git status --porcelain`. A review that follows diffs from these HEADs. No implementer may touch the listed uncommitted work. If the file is there from an earlier, unfinished build of this plan, keep it.
- Without `--worktree`, the implementers work in the current checkout on the current branch, whatever it is, including the default branch.
- With `--worktree`, create a worktree on a new branch from HEAD named after the task, as the backend's panes file says. Copy `plan.md` into it at the same path under `.agents/tasks/<task>/` and commit it there as `docs: plan for <title>`, so the agents can read it. From here on that worktree is the checkout for this stage and for a review that follows, and its copy of the plan is the plan: write both paths to the record's Paths block. The rest of the task folder stays in the original checkout; agents whose checkout is the worktree get it as an extra readable directory per `panes.md`. Extra repos are used as they are.

## The queue

Write `$D/implement/queue.tsv`, one turn per line, an id, a tab, and what the turn does:

- One line per step to build, in plan order: the id is `s` and the plan's step number, and the text is `Step <N> of the plan: <the step's title>`. That is every step, or with "ready steps only" every ready step whose dependencies are built; blocked steps and anything that depends on them get no line.
- A last line with the id `note`: `Commit the plan's As built section as "docs: as-built note for <title>", staging the plan file alone. Change nothing else.`

Never merge two steps into one line or split one across two. A step is the plan's unit of check and commit.

If the queue is there from an earlier, unfinished build of this plan, keep it and the turn folders beside it: the script skips every turn marked done. Append lines for steps the user has unblocked since, and when the old `note` turn is done, a new last line `note2` with the same text.

Write `$D/implement/repos` too, the path of every checkout, one per line. The script uses it to confirm that a turn reported done left a commit.

## The brief

Write `$D/implement/brief.md`. It holds the standing instructions, and every implementer reads it in its first turn, so it names no agent and no step. It states:

- the plan's path, read in full before the first step. The task's brief and the council record are not inputs: the plan must suffice, and where it does not, that is reported, not worked around;
- the repos with paths, branches and the HEADs from `before.md`, which is primary, and the uncommitted state to leave alone;
- that the work arrives one step per turn, and that other implementers may have built earlier steps. Before its first step the agent reads the plan's As built section and `git log <before>..HEAD --oneline` in each repo to see what is built, and `git status --porcelain`. With no step built yet, it confirms that the revision in Current behaviour still matches the code. Uncommitted changes that `before.md` does not list, other than the plan file, are an earlier implementer's unfinished work on the step it is about to be given: it finishes or redoes them as part of that step;
- the job in a turn: follow the plan's For the implementer block; build the one step the turn names; run its Check, which names the targeted tests for this step, and lint on the files it changed, fixing what fails. Never run a whole suite or the Testing strategy's Before handoff command: the verifier runs that once, when the queue is finished; commit with a conventional message such as `feat(scope): …`, `fix(scope): …`, `test: …` or `docs: …`, with no attribution lines of any kind, staging only the files the step changed, by path, never `git add -A`, `git add .` or `git commit -a`; then stop. Never push; never create or switch branches; never touch other uncommitted work; never start the next step; in the task folder, commit nothing but `plan.md`, and that only when a turn says to;
- the As built note: a dated `## As built (<date>)` section at the end of the plan file, created by whoever builds first. After each step the agent appends to it: a line for the step, the assumptions taken, deviations and why, anything left, and anything the next step's builder needs that the plan does not say. The plan file stays uncommitted between steps; the queue's last turn commits it;
- how to decide: decisions in the plan are settled. Routine details are the agent's to resolve, choosing the simpler option that fits the existing code and recording it under As built as an assumption. It does not ask questions;
- scope: handle the cases the plan names. A rare or future case the plan does not name is noted under As built, not built;
- when to stop: a step whose Verified today no longer matches the code in a way that affects the change; a decision that cannot be honoured; a check that cannot pass without changing a decision; or anything the plan's For the implementer block calls drift. Then it leaves the work in place, writes what it found under As built, commits the plan file alone as `docs: as-built note for <title>`, and reports blocked;
- secrets: never open env, credential or key files, never commit one, never quote a secret;
- the turn report, between the marker lines each turn's message gives: the step and whether it is done or blocked; the check run and its result; the files changed; the commit hash per repo; deviations and assumptions; then one line, `STATUS: done` or `STATUS: blocked`. At most 150 words.

## Starting an implementer

Read `panes.md` and the backend's panes file and use the implementer variants: one tab, auto mode, write access to the primary repo and each extra repo. The first implementer is `<task>-impl`, the ones that replace it `-impl2`, `-impl3` and so on, all of the kind and model `--implementer` gave. Only one is open at a time.

For Claude, make a session id with `uuidgen | tr 'A-Z' 'a-z'` and start it with `--session-id <id>`. That names its session log, which is how the script reads its context size, and `claude --resume <id>` reopens the conversation after its tab is closed. Add each implementer to the record's roster as it starts: name, kind, model, tab, pane or terminal, and session id.

## Running the queue

```bash
~/.claude/skills/council/scripts/implement.sh run "$D/implement" "$S" <name> <log>
```

Under hc the agent is `<name>=<terminal>`. `<log>` is `claude:<session id>`, or `codex`. Run it in the background and continue when it exits.

The script sends the next unfinished line of the queue, waits for the turn to end in nine-minute chunks for up to two hours, saves the report to `$D/implement/<id>/report.md`, marks the turn done, and goes on to the next line. Before each turn it reads the agent's context size and returns instead of sending when the size is at or past the limit. It writes `$D/implement/status` when it returns: the outcome, the turn it concerns and a file to read.

The limit is 350000 tokens, which is 35% of a 1M window, and `COUNCIL_CONTEXT_LIMIT` changes it. The worst case is the limit plus one step. Codex's log records the model's window, and the script lowers the limit to half of it when that is smaller. Claude's log does not, so when the user names a Claude model with a 200k window, set `COUNCIL_CONTEXT_LIMIT=100000`. Each read goes to `$D/implement/context.tsv`.

Then, by outcome:

- `finished`: every line is done. Go to Verifying.
- `rotate`: the agent is past the limit, or its log could not be read after a turn, which counts the same. Replace it as below.
- `stopped`: the agent reported that it cannot finish the step. Read the turn's report and the As built section, then the code they point at, and settle it as "Who decides" in `SKILL.md` says. When the decision is yours or the council's, write it into the plan, add `Read the plan's "Decisions during implementation" note first.` to the end of that step's line in `queue.tsv`, and `run` again, which sends the same step. When it is the user's, this is the stage's `blocked at step <N>`: verify what exists and report it, and once the user has settled it and the decision is in the plan, `run` again the same way.
- `nocommit`: the agent reported done and no HEAD moved. Read the report and `git status`. If the step needed no change, write `done` to `$D/implement/<id>/status` and `run` again. Otherwise the outcome is `failed`.
- `blocked`: the agent is at a prompt auto mode would not approve, or a question. Read its last 80 lines. Tell the user what is being asked and what you would answer, and wait. Once the user has answered in the pane, resume with the script's `wait` form, which waits for that turn without prompting and then goes on.
- `timeout`: the turn passed its cap. Read the pane. If the agent is still working sensibly, say so and run `wait` once more; otherwise report what is in place.
- `missing`: the turn ended without a report. Read the file the status names and the git log. `run` again sends the same step, and an agent that has already committed it reports it instead of redoing it. Do that once.
- `stalled` or `error`: inspect the agent's state and the transcript. If the agent is gone, start the next implementer and `run`; it gets the same step and finds what the last one left in the tree.

## Replacing an implementer

On `rotate`, before the next agent starts, check what this one built, in every repo:

1. `git status --porcelain` shows only what `before.md` listed, plus the plan file.
2. `git log <before>..HEAD --oneline` has a commit for each turn this agent finished, with conventional messages and no attribution lines, and `--name-only` shows nothing in the task folder except `plan.md`.
3. The plan's As built section has lines for each of those steps.
4. Read the agent's turn reports for deviations that change what a later step should do.

No test run here: each step's Check ran in its turn, and the full suite runs when the queue is finished. If a check fails, stop: leave the tab open, write `outcome: failed` and report.

When they pass, close the agent's tab as the backend's panes file says. The script has already saved its transcript to `$D/implement/transcripts/<name>.txt`. Note the replacement in the record with the agent's last context size. Then start the next implementer and `run` the same command with its name and log. A fresh agent spends tens of thousands of tokens reading the plan and finding its place, which is why the stage replaces on measurement and not after every step.

## Verifying

The reports are claims. Once the queue is finished, verify in every repo:

1. `git status --porcelain`: only what `before.md` listed. Anything else means a step was not committed; record it.
2. `git log <before>..HEAD --oneline`: commits for every step claimed done, conventional messages, no attribution lines. `git log <before>..HEAD --name-only` shows nothing in the task folder except `plan.md`, and no file outside the steps' scope.
3. Run the Testing strategy's Before handoff command once, and the repo's lint, yourself. For a plan without one, use the repo's affected-tests command when its testing docs name one, else the Testing strategy's commands. Never a partial or impacted-only selection. Report their output, not the agents' summaries.
4. The As built note exists in the plan and covers every step claimed done and every assumption the reports list.
5. Each step's Check was actually run, from the transcripts or by re-running it.

**When a check fails.** A failing test, a lint error or a step's Check that does not pass is not yet the end of the stage. First find out whose it is. A failure in code the build did not touch may be older than the build: show that it is, for example by running that one test in a detached worktree at the `before` HEAD, made under `$S` and removed afterwards, never by switching the checkout. A failure shown to predate the build is recorded in `verification.md` as pre-existing and does not fail the stage.

What the build broke goes back to the implementer as a repair turn, for at most two rounds:

1. Write `$D/implement/repair<K>.md`: the command, the tests or lint errors that fail, the output that shows why, and your reading of the cause with file references.
2. Append to `queue.tsv` a line with the id `r<K>`: `Repair <K>: make the checks in <path of repair<K>.md> pass. Change no decision of the plan and no test's intent. Commit as fix(scope): … or test: …, and add a line to As built.` Then a new last line for the As built note, `note2`, `note3` and so on, as under "The queue".
3. `run` the script again with the implementer that is still open. It is replaced on `rotate` as usual.
4. Verify again, from the top of this list.

A repair that cannot be made without changing a decision is not a repair: the implementer reports blocked, and it goes through "Who decides" in `SKILL.md`. What still fails after the second round makes the outcome `failed`. So does evidence that no code change answers, at once and without a repair turn: a commit that touches files outside the steps' scope, attribution lines in a message, or a commit in the task folder beyond `plan.md`. Undoing those rewrites history, which is the user's call.

Write `$D/implement/verification.md`. Its first line carries the pipeline's own completion condition, not merely whether the checks passed: `outcome: done` when every authorized step is built and verified, `outcome: blocked at step <N>` when an implementer stopped there and what exists verified, or `outcome: failed` when a check still fails after its repair turns, or the reports and the evidence disagree. Then what was checked, what passed, what did not, each repair round and what it fixed, failures shown to be pre-existing, and every discrepancy. Note each implementer's start and end and the steps it built, from `$D/implement/timing.tsv`, in the record.

On `outcome: done`, close the last implementer's tab. On any other outcome leave it open: the user may need to answer in it, and a later `run` of the script can continue with it.

## Result

In `implement`: report the status, what was built in a few sentences, how many implementers it took, the commits per repo, the verification results, the decisions you took alone or after a consult, and where the As built note is. If blocked, say at which step and why, what is in place, and what the user needs to decide. Then stop. Do not fix the implementation yourself; `review` is the next step and the user runs it.

In `run`: on `outcome: done`, continue to the review stage without asking. On any other outcome, stop the pipeline, report as above, and say how to resume: `implement` again once the blocker is settled, or `review` on what is there.
