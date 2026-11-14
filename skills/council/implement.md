# Implement stage

Read this at preflight of `implement`, or when `run` reaches its implementation stage. One agent builds the plan in its own tab. This session starts it, hands it the plan, waits and verifies the result itself. Stage files live under `$D/implement/`.

## Preflight additions

- Resolve the plan. In `run` it is the plan just written. Otherwise `--plan <path>` when given, else the discovery in `review.md` under "Resolve the plan first". It must have Implementation plan and Testing strategy sections; an older decision-only record is not a plan, so say so and stop.
- Every repo the plan names must be present as the primary repo or a `--repo`. Compare the revision in the plan's Current behaviour with HEAD in each; a difference is not a blocker, but it goes into the prompt as a fact for the agent to check against.
- Read the plan's Constraints and open questions. A step is blocked when a blocker names it, or when its Depends on line points at a blocked step; every other step is ready. With no blockers, proceed. Otherwise ask the user once, in one message: each blocker, the steps it holds up, and your recommendation. They resolve the blockers or say "ready steps only". Write their answers into the plan as a dated `## Decisions before implementation (<date>)` note before the implementer starts, so the plan stays its only input. In `run` this is the one pause between plan and implementation, taken only when the plan stage could not settle something.
- The index must be empty in every repo: `git diff --cached --quiet` succeeds. Unstaged and untracked work may stay, but anything staged would ride into the agent's commits, since `git commit` takes the whole index; ask the user to commit or unstage it first.
- Record the branch and HEAD of every repo in `$D/implement/before.md`, with any uncommitted changes listed from `git status --porcelain`. A review that follows diffs from these HEADs. The implementer must not touch the listed uncommitted work.
- Without `--worktree`, the implementer works in the current checkout on the current branch, whatever it is, including the default branch.
- With `--worktree`, create a worktree on a new branch from HEAD named after the task, as the backend's panes file says. Copy `plan.md` into it at the same path under `.agents/tasks/<task>/` and commit it there as `docs: plan for <title>`, so the agent can read it. From here on that worktree is the checkout for this stage and for a review that follows, and its copy of the plan is the plan: write both paths to the record's Paths block. The rest of the task folder stays in the original checkout; agents whose checkout is the worktree get it as an extra readable directory per `panes.md`. Extra repos are used as they are.

## Starting the implementer

Read `panes.md` and the backend's panes file and use the implementer variants: one tab, auto mode, write access to the primary repo and each extra repo.

## The prompt

Write `$D/implement/prompt.md` and send it with the script below. It states:

- the agent's name;
- the plan's path, read in full before anything else. The brief and the council record are not inputs: the plan must suffice, and where it does not, that is reported, not worked around;
- the repos with paths, branches and HEADs, which is primary, and the uncommitted state to leave alone;
- which steps to build: all of them, or with "ready steps only" every ready step whose dependencies are built, in plan order, skipping blocked steps and anything that depends on them, and listing the skipped steps as left in the As built note;
- the job: follow the plan's For the implementer block; confirm that the revision in Current behaviour still matches the code; work the steps in order; after each step run its Check and the lint or test commands the Testing strategy names for it, fixing what fails before moving on; commit after each step with a conventional message such as `feat(scope): …`, `fix(scope): …`, `test: …` or `docs: …`, with no attribution lines of any kind, staging only the files that step changed, by path, never `git add -A`, `git add .` or `git commit -a`; never push; never create or switch branches; never touch other uncommitted work; in the task folder, commit nothing but `plan.md`;
- how to decide: decisions in the plan are settled. Routine details are the agent's to resolve, choosing the simpler option that fits the existing code and recording it under As built as an assumption. It does not ask questions;
- scope: handle the cases the plan names. A rare or future case the plan does not name is noted under As built, not built;
- when to stop: a step whose Verified today no longer matches the code in a way that affects the change; a decision that cannot be honoured; a check that cannot pass without changing a decision; or anything the plan's For the implementer block calls drift. Then it stops at that step, leaves the work in place, writes what it found under As built, and reports blocked;
- the As built note: a dated `## As built (<date>)` section appended to the plan file, one line per step done, the assumptions taken, deviations and why, and anything left; committed as `docs: as-built note for <title>`;
- secrets: never open env, credential or key files, never commit one, never quote a secret;
- the report: opens with a line containing only `IMPLEMENT <name> implement` and closes with a line containing only `END IMPLEMENT implement`. The last word is the turn's folder name, so a report from another turn cannot pass for this one; fix turns use `fix1`, `fix2`. Between them, for each step: done, skipped or blocked, the check run and its result, the files changed. Then deviations and assumptions. Then the final commit hash per repo. Then one line, `STATUS: done` or `STATUS: blocked at step <N>`. At most 600 words.

## Waiting

```bash
~/.claude/skills/council/scripts/implement.sh run "$D/implement" "$S" <name>
```

Under hc the last argument is `<name>=<terminal>`. Run it in the background and continue when it exits. It sends the prompt, then waits in nine-minute chunks for up to two hours by default, and writes `$D/implement/status` with one of `answered`, `blocked`, `stalled`, `timeout`, `missing` or `error:<code>` and the file to read. On `answered`, the report is in `$D/implement/report.md`. Then:

- `blocked`: the agent is at a prompt auto mode would not approve, or a question. Read its last 80 lines. Tell the user what is being asked and what you would answer, and wait. Once the user has answered in the pane, resume with the script's `wait` form, which waits without prompting.
- `timeout`: the cap passed. Read the pane. If the agent is still working sensibly, say so and run `wait` once more; otherwise report what is in place.
- `missing`: the turn ended without a report. Read the transcript tail and the git log; the work may be complete. Verify as below. If the log shows commits, prompt once more asking only for the report in the stated format.
- `stalled` or `error`: inspect the agent's state and the transcript, and report.

## Verifying

The report is a claim. Verify in every repo:

1. `git status --porcelain`: only what `before.md` listed. Anything else means a step was not committed; record it.
2. `git log <before>..HEAD --oneline`: commits for every step claimed done, conventional messages, no attribution lines. `git log <before>..HEAD --name-only` shows nothing in the task folder except `plan.md`, and no file outside the steps' scope.
3. Run the Testing strategy's commands and the repo's lint yourself. Report their output, not the agent's summary.
4. The As built note exists in the plan and covers every step claimed done and every assumption the report lists.
5. Each step's Check was actually run, from the transcript or by re-running it.

Write `$D/implement/verification.md`. Its first line carries the pipeline's own completion condition, not merely whether the checks passed: `outcome: done` when every authorized step is built and verified, `outcome: blocked at step <N>` when the implementer stopped there and what exists verified, or `outcome: failed` when a check failed or the report and the evidence disagree. Then what was checked, what passed, what did not, and every discrepancy. Note the implementer's start and end from `$D/implement/timing.tsv` in the record.

## Result

In `implement`: report the status, what was built in a few sentences, the commits per repo, the verification results, and where the As built note is. If blocked, say at which step and why, what is in place, and what the user needs to decide. Then stop. Do not fix the implementation yourself; `review` is the next step and the user runs it. Leave the implementer's tab open: a review that follows hands it the findings to fix.

In `run`: on `outcome: done`, continue to the review stage without asking. On any other outcome, stop the pipeline, report as above, and say how to resume: `implement` again once the blocker is settled, or `review` on what is there.
