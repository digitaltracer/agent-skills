# Plan stage

Read this once the panes are open in `plan` or `run`, before the fact check. `SKILL.md` holds the shared protocol; this file says what the fact check and the rounds ask for and what the plan looks like. Fact check files live under `$D/facts/`, round files under `$D/debate/`.

## The fact check

Before round one the debaters check the brief. You wrote it from your own reading of the repos, and the user approved part one, its task and scope, not the file references in part two. A wrong claim in it becomes the ground every position stands on, then the plan's Current behaviour, then what the implementer builds and what the reviewers judge against. So the debate starts only after agents who did not write the brief have tested its facts.

It is at most two passes, run with the round script like any round: `round.sh run "$D/facts" "$S" F1 <name>...`. The passes are labelled `F1` and `F2` so their markers cannot be taken for a debate round's. They are not debate rounds and do not count against the round cap or `--rounds`. Statuses are handled as under "Running a round" in `SKILL.md`, and the baseline comparison applies after each pass. An agent taken out here is out of the debate. Fewer than two answers in pass one means stop and report.

### Pass one is blind

Write one prompt per agent to `$D/facts/rF1/<name>.prompt.md` under the shared prompt rules in `SKILL.md`, with these differences:

- It says this is a check of the brief before a debate with other models, answered independently, and that no approach or design is wanted yet.
- The agent reads `$D/brief.md` and then the code behind each numbered claim. For the Missing section it searches past the files the brief names, but only for things that touch what the brief names.
- The answer opens with a line containing only `ROUND F1 <name>` and closes with a line containing only `END ROUND F1`.

Ask for these headings:

- **Claims.** One line per numbered claim in the brief: `confirmed` with the file and line the agent read, `wrong` with what the code does there, or `unverified` with the reason, such as behaviour that depends on what is deployed. A verdict without a reference counts as unverified.
- **Missing.** What bears on the task and is not in the brief: another caller, writer or reader of a component the brief names, a second path to the same behaviour, a binding rule the brief does not cite. Each with a file reference. An agent that finds nothing lists the searches it ran, so "none" can be checked.
- **Premise.** Whether the problem in Task exists in the code as stated, whether the cause the brief names is the cause, and whether what is asked for already exists. Part one of the brief is the user's, so the agent does not change the task, the criteria, the non-goals or what the user decided. It says where the code contradicts them.

Budget: 500 words.

### Settling the claims

Read every answer, then open the code. Read the cited lines again for each claim an agent marked wrong or unverified, each claim the agents split on, and each Missing or Premise point that has a reference. Do not settle one from memory. You wrote the claim, so your recollection of checking it is the thing under test. An agent's correction is a claim too and gets the same reading. Three agents confirming a claim does not make it true, and one objecting does not make it false. The code decides.

Each claim ends in one state:

- **Stands.** You have read the code that supports it, and no agent holds an objection with a file reference that you could not refute.
- **Corrected.** Rewrite it in place in the brief, with the reference you read.
- **Added.** A Missing point that is real and inside the approved task becomes a new numbered claim.
- **Disputed.** Reading the code does not settle it. Move it out of Repos, Binding rules or Known facts into Questions for the agents, with both readings and their references.
- **Not in the code.** It depends on what is deployed, on data, or on a service outside the repos. Move it into Questions for the user.

List every change in a dated "Revised after fact check" section at the end of the brief: what the claim said, what it says now, and the reference.

### Pass two, only when something changed

Skip it when pass one left every claim standing, added none and left the premise intact. Otherwise write prompts to `$D/facts/rF2/<name>.prompt.md` that hold only the corrected, added and disputed claims as the brief now states them, each with the reference you read. Write them in your own words, with no agent named and no agent's text pasted. Each agent answers per claim with `confirmed`, or `objection` and a file reference, between `ROUND F2 <name>` and `END ROUND F2`. Budget: 200 words. An objection without a reference does not count, and an agent that gives no answer has not objected.

Read the code for each referenced objection. One that holds corrects the claim again, and the Revised section says no agent checked that last wording. One you cannot settle makes the claim disputed. There is no third pass. A claim nobody can settle in two is not a fact, and the debate treats it as an open question.

### When to stop for the user

Corrections of fact go into the brief and the run continues without asking. Stop before round one and tell the user, in one message, when any of these holds:

- A correction changes what the Task, Criteria, Non-goals or a line under Decided by the user mean, or sets two of them against each other.
- The premise fails: the problem does not exist as stated, its cause is not the one the brief names, or what is asked for already exists.
- A Missing point is real and crosses a non-goal.
- The task or a criterion turns on a claim that is not in the code.

For each, give what the brief said, what the code shows with its reference, and your recommendation. Apply the answer to the brief and note it and its time in the record. A claim that is not in the code and that the task does not turn on moves to Assumed in part one, and the plan carries it as an open question.

### Into round one

Append to `$D/record.md` each claim's state, which agent flagged what, what you read to settle it, and anything the user decided, then a line saying the fact check ended, with the time and how many passes it took. `resume` looks for that line. Round one prompts say the brief has been checked, point at its Revised section, and list the disputed claims as open questions: a position either settles one with evidence or does not depend on it. From here an agent reopens a claim only with a file reference that contradicts it.

## Round one

Besides the shared prompt rules, ask each agent for the following, under exactly these headings so answers can be compared:

- **Position.** The approach it recommends, in a paragraph.
- **Reasoning.** Why, against the brief's criteria, with a file reference for every claim about the code.
- **Outline.** The components or files that change, the order and the dependencies between changes, the invariants the change must keep and which way each fails, and how the result is verified.
- **Assumptions.** Including anything it wanted to look at outside the brief, one line each.
- **Confidence.** A number from 0 to 100.

Budget: 800 words. It is the grounding round, so it gets more room than the others.

## The draft plan

As soon as a viable approach emerges, usually right after round one, write `$D/debate/draft.md` in the full template below, not as notes. Verify every file reference yourself and mark proposed files as proposed. Do this before the next round, not after the rounds are spent: the draft is what round two checks. If round one already settles the decision, round two is the check.

## Round two

The shared round-two prompt, plus the path of the draft plan. Besides the disputed points, ask for:

- A plan check, which the agent does even when it agrees with the decision: omissions; contradictions; ordering problems; an invariant stated under Decisions that no step carries; a step whose check would not catch the failure it guards against; an acceptance criterion no step delivers; a file reference that does not match the code.
- The Position section opening with `CONSENSUS:` only when the agent genuinely agrees with the group's decision.

Budget: 400 words, same headings, same markers.

## Round three

Under the shared rule for a third round, which here also covers a fact that would close a material gap in the plan. Ask about that fact alone. Update the draft and have it checked in the same round.

## Deciding

If a cap, a blocker or an agent failure prevents checking the latest draft, deliver it with that limit stated; never add a round outside the budget or claim an unchecked revision was reviewed.

## The plan

Write one document to `$D/plan.md` and add its path to the record's Paths block. The opening section is enough for a reader who only wants the result; the rest is enough to implement without reconstructing the debate. The reasoning travels with the steps, because an implementer reads steps, not rationale. Headings, in this order:

1. **Outcome.** The task in a sentence, what was decided, what changes and the practical consequence. A paragraph or two.
2. **Current behaviour.** From part two of the brief as it stands after the fact check: the components involved, what each does today, with file references. This is the ground the steps stand on. Note the revision inspected, per repo.
3. **Decisions.** A table with one row per decision: the decision; why, in a sentence that names the evidence or criterion; the strongest rejected alternative and why it lost, was deferred or was adopted in part. Number the rows; steps refer to them.
4. **Scope and acceptance criteria.** What is delivered, explicit exclusions, and observable conditions for done, numbered. Name the failure cases the change must handle; the implementer builds no others.
5. **Implementation plan.** Ordered steps. Each step has:
   - **Change.** What is added or altered, concretely, tied to files or components. Proposed new files are marked proposed.
   - **Implements.** Which decision, and why this step is the way to honour it.
   - **Invariant.** What must stay true while and after this step runs, and which way it fails when something goes wrong, such as toward deny, toward a duplicate, or toward refusing the request.
   - **Verified today.** What the touched code does now, with references, so the implementer can tell drift from design.
   - **Depends on.** Earlier steps or external setup.
   - **Check.** The test or observable check that proves this step, named concretely, with the command when the repository has one. Targeted: the test files or test names this step adds or touches, never a whole suite.

   Specify enough to preserve every decision while leaving routine coding to the implementer. Do not write the implementation, and do not invent abstractions the decisions do not need.
6. **Testing strategy.** Map each acceptance criterion to tests or checks. Give commands verified from the repository; label proposed tests and unverified commands. State required services or setup. End with **Before handoff**: the one command that runs every suite the whole change can affect, run once after the last step. Use the repo's affected-tests command when its testing docs name one (in Relay, `uv run python scripts/test_affected.py --base <before>`), otherwise the full suites of the services the change touches. These are planned checks, not claims that tests passed.
7. **Constraints and open questions.** Settled constraints, implementation discretion, assumptions. Each open question is marked blocker or non-blocking assumption, with the steps it affects. Say which steps are ready and which are blocked; never call a blocked plan ready.
8. **For the implementer.** What to re-verify before starting, in particular that the revision in Current behaviour still matches; the order to work in; that each step ends with its Check and a commit; where to record as-built notes, which is a dated "As built" section at the end of this document; and what counts as drift worth stopping for versus a routine detail to resolve alone.
9. **Verification status.** Which repos and revisions were inspected, what was checked against code and what came from memory, what the fact check corrected in the brief and which claims stayed disputed, and whether the final plan or any material revision went unchecked by the agents.

## Before saving

Reconcile the plan with the final decisions and the round-two feedback: every accepted plan-check point is either fixed in the plan or listed under open questions with a reason. Then write the final resolution to `$D/record.md`: what each agent conceded or held, and how each material objection was resolved.

## Final message

In `plan`: the outcome in a few sentences, the plan's path, what the fact check corrected in the brief, and blockers or limits on the plan's review. Then stop. Do not begin implementing.

In `run`: say the plan is saved and where, then continue to the implementation stage without asking.
