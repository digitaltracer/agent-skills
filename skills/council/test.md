# Test stage

Read this at preflight of `test`. The subject is what a plan says must be proved: the scenarios of a test plan, or the Testing strategy of a build plan. Each test gets a fresh tester in its own tab, which runs that one test and is closed when its result is filed. Testers change nothing: no code, no commit, no configuration. What fails is verified by this session, listed as bugs, fixed by an implementer when the user picks it, and tested again. Stage files live under `$D/test/`, or `$D/test-2/` and so on for a later test run of the same task; read `test/` below accordingly.

`test` is not part of `run`. Most tests need something deployed between the build and the test, and the user starts this stage when that is in place.

## Why one tester per test

A tester that drives a browser or reads logs fills its context within a few tests, and a test run in the leftovers of another inherits its browser session, its data and its mistakes. So no tester runs two tests. What one test must hand to a later one travels in its report, on a `Shared:` line, and nowhere else.

## Preflight additions

- Resolve the plan as `review.md` says under "Resolve the plan first". The task folder is the plan's. With no plan, stop and say that `test` runs the tests a plan names, and that `/council plan` can write a test plan.
- Every repo the plan names must be present as the primary repo or a `--repo`. The trees do not have to be clean. Record each repo's branch, HEAD and `git status --porcelain` in `$D/test/before.md`, and write `$D/test/repos`, the path of every checkout, one per line. The script holds testers to that state.
- Free text after `test` in the invocation is notes for the testers: the environment, URLs, accounts, what to skip. Write them to `$D/test/notes.md` with the plan's As built and Review notes in summary, so a tester does not report a settled deviation as a failure.
- Find out what the tests run against and whether it is there: the environment, the revision deployed in it against HEAD, the accounts and sessions the tests need, the MCP servers and commands that reach them. Check what you can check yourself. Ask the user once, in one message, for what you cannot find or reach, before any tester opens. What they cannot provide now makes the tests that need it `deferred`, not a reason to wait.
- `--tester claude [with <model>]` names the tester; omitted, it is Claude with its configured model. Testers are Claude only: no other CLI can keep its tools while refusing commits and cluster changes.

## The test list

Write `$D/test/tests.tsv`, one test per line: an id, a tab, and what the test is.

- Ids are `t01`, `t02` and so on, in the order the tests run.
- The text names the test where the plan defines it, by heading and title, such as `Scenario B3 of the plan: a returning visitor keeps its owner`. A tester given a line must be able to find its steps and its expected result in the plan without guessing.
- One line is one thing that can pass or fail on its own. Group steps only when they cannot be judged apart; never put two scenarios on one line, because a failure must point at one thing.
- Checks that the environment is the one the plan assumes come first, each with a third field `gate`: the deployed revisions, the services up, the accounts signed in. A gate test that does not pass ends the run, since every result after it would be about the wrong system.
- A test that needs what another one creates comes after it.

## The brief

Write `$D/test/brief.md`. It holds the standing instructions, and every tester reads it before its test, so it names no agent and no test. It states:

- the plan's path and the sections to read, and that the turn names the one test this tester runs. It reads that test in the plan, runs it and stops. It never starts another test;
- the notes path, and that it reads `$D/test/results.md` first: the top of it, and every `Shared:` line, which is what earlier testers created that this test may need;
- what the tests run against, from the notes: the environment, the URLs, which accounts are signed in where;
- what it may use, each named with its purpose: its shell; the MCP servers this run needs, such as the browser for the product's pages or a database server for read-only queries; read-only cluster commands such as get, logs and describe;
- what it never does: change code or any tracked file; commit, push, create or switch a branch; write to a database except through the product's own UI or API as the plan says; change the cluster or any service's configuration; run a migration or an operator script; open env, credential or key files or quote a secret; type a password or any credential; trigger a browser alert or confirm dialog;
- that it never asks the user and never waits for them. A part that needs the user is `deferred`, with exactly what they must do, and it goes on with the rest;
- evidence: every verdict rests on something observed and quoted, such as the command and its output, a row, an id, a log line, what the page showed. A failure gives what was expected, what happened, and the shortest way to see it again;
- the turn report, between the marker lines the turn's message gives: the test; a line `RESULT: pass`, `RESULT: fail`, `RESULT: not-runnable` when the environment is not what the plan assumes, with what is missing, or `RESULT: deferred` when it needs the user. When parts of the test end differently, each part gets its verdict in a line and `RESULT:` carries the worst, in the order fail, not-runnable, deferred, pass. Then the evidence; a line `Shared:` with the ids and data it created that later tests need, or none; a line `Needs the user:` or none; then `STATUS: done` when the test ran to a result, whatever the result, or `STATUS: blocked` when it could not work at all. A gate test that does not pass reports `STATUS: blocked`. At most 250 words.

Start `$D/test/results.md` yourself before the first tester: a title, the environment and the revisions under test, and an empty "Waiting on the user" list. The script appends every tester's report under a heading for its test.

## Running the tests

Read `panes.md` for the tester's flags. The script opens and closes the tabs itself, so the backend's panes file is needed only to inspect a tester.

```bash
~/.claude/skills/council/scripts/test.sh run "$D/test" "$S" <name-prefix> <folder> claude <flags>
```

`<name-prefix>` is the first 12 characters of the task folder's name, so testers are `<prefix>-t01` and so on. `<folder>` is the primary repo. The flags are the tester's from `panes.md`, with `--session-id {SESSION}` written literally: the script gives each tester a new id. Run it in the background and continue when it exits.

For each test without a result, in order, the script opens a tester, sends it the test, waits for its report, files the report in `$D/test/results.md`, writes the result to `$D/test/<id>/result` and a line to `$D/test/progress.tsv`, and closes the tab. A tester that died, timed out or gave no report is replaced once by a fresh one. After the second, the test gets the result `error` and the run goes on. The script writes `$D/test/status` when it returns. By outcome:

- `finished`: every test has a result. Go to Reading the results.
- `gate`: a gate test did not pass. Read its report. If the environment is wrong, tell the user what is wrong and wait; once it is put right, delete that test's `result` file and run the script again. If the test itself is wrong, correct its line and do the same.
- `blocked`: a tester is at a dialog and its tab is open. Read its last 80 lines, tell the user what it asks and what you would answer, and wait. Once the user has answered in the pane, run the same command again; the script goes on with that tester.
- `wrote`: a tester moved a HEAD or changed tracked files, and its tab is open. Find what changed with `git status` and `git diff` and report it; the user decides what happens to the change. Then close the tab as the backend's panes file says, delete `$D/test/<id>/agent`, and run again, which gives the test a fresh tester.
- `error:<why>`: a tester could not be started. Read the file the status names; an unknown model or a login prompt ends the stage until it is settled.

Update the state file each time the script is started and each time it returns, with the command, so a compaction mid-run costs nothing.

## Reading the results

`progress.tsv` has one line per test: the time, the id, how the turn ended, the result, the tester and its tab. Read it first; read a report in `results.md` only for a test that did not pass.

- `pass`: nothing to do.
- `fail`: a claim, like a reviewer's finding. Verify it before it counts, as below.
- `not-runnable`, `deferred`: collect what is missing and what the user must do into the "Waiting on the user" list at the top of `results.md`.
- `blocked`: the tester could not work. Read its report for the cause.
- `error`, `unstated`: two testers failed to report, or the report had no `RESULT:` line. Read the transcript in `$D/test/<id>/transcripts/`. Run the test again as a new line when the cause is gone.

A test is run again as a new line at the end of `tests.tsv`, never by editing its old result: the id is the old one with `.r1`, then `.r2`, and the text is the same. Both results stay in `results.md`.

**Verifying a failure.** Read the code behind each `fail` before it becomes a bug. Three things can be wrong, and only one of them is the product: the code, in which case it is a bug; the test, when the plan's expected result is wrong or stale, which is a plan amendment; or the environment, when what is deployed is not what was built, which goes on the waiting list. A failure you cannot place stays open with what is missing, and is neither fixed nor dropped.

## The report

Write `$D/test-report.md`, or `test-report-2.md` and so on when the task has been tested before, and add its path to the record's Paths block. Sections:

1. **Tested.** The plan, the environment, each repo with the revision deployed and its HEAD.
2. **Totals.** How many tests ended in each result, and the tests behind every result other than pass, by what they test and not by id alone.
3. **Bugs.** Numbered, so the user can pick by number. Each: what goes wrong in a sentence, as a user of the product would see it; the test that showed it; the evidence; where in the code and why; the fix in a line or two; and its scope: in scope, follow-up work, or a decision only the user can make, with your recommendation.
4. **Plan amendments.** Tests whose expected result was wrong, and what the plan should now say.
5. **Waiting on the user.** What is deferred or not runnable, and exactly what each needs.
6. **Not a bug.** Failures traced to the environment or dismissed, one line each with the evidence, so the user can overrule.
7. **Status.** Filled in after the fixes: what was fixed and by which commits, the result of each test run again, and what remains.

No tester names anywhere in the report.

## The gate

Without `--autofix`, present the report and stop. Fix nothing until the user replies. They answer in numbers, "all", "none" or prose, and their selection is the permission: fix exactly what they chose, and ask once if the selection is ambiguous. A reply that asks about a bug, comments on one or asks for something later is not a selection: answer it and keep waiting. When there is no bug in scope, say so and finish without waiting.

With `--autofix`, the in-scope bugs are fixed without waiting. Follow-up work and anything that is the user's decision are never fixed by `--autofix`.

## Fixing and testing again

An implementer applies the fixes, never this session and never a tester. It is the fix stage of `review.md` under "Applying", with bugs in place of findings: a fresh implementer of the kind and model `--implementer` gave or its default, with the next free name in the task's `-impl` sequence, one bug per turn with a commit each, through `implement.sh` and the same context limit. The queue folder is `$D/test/fix1/`, with `findings.md` holding the selected bugs, and the same index and HEAD check before the first turn. A bug whose fix stops goes through "Who decides" in `SKILL.md`. When the queue is finished, verify the commits, run lint and the tests the fixes touch yourself, and close the implementer's tab.

The fixes are in a commit, not yet in what the tests run against. Say what has to be deployed and ask the user to deploy it, or do it when they have told you how and said you may. Never push or deploy on your own.

Then run again every test that failed on a fixed bug, and every test that touches the same code, as new lines in `tests.tsv`, and run the script again. A bug that still fails goes back to the implementer once more through `$D/test/fix2/`. After that, what remains is reported as residue, not looped.

## Keeping the plan true

Once the report is final, append a dated `## Tests (<date>)` note to the plan file: the totals, the bugs fixed with their commits, the Plan amendments section as written, and what is still waiting on the user. Leave this edit uncommitted and say so.

## Result

Report the totals, the bugs and what was fixed, what was run again and how it ended, what waits on the user, and the paths of the report and of `results.md`. Then stop.
