# Plan stage

Read this at Phase 2 of `plan` or `run`. `SKILL.md` holds the shared protocol; this file says what the rounds ask for and what the plan looks like. Round files live under `$D/debate/`.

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
2. **Current behaviour.** From the brief: the components involved, what each does today, with file references. This is the ground the steps stand on. Note the revision inspected, per repo.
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
9. **Verification status.** Which repos and revisions were inspected, what was checked against code and what came from memory, and whether the final plan or any material revision went unchecked by the agents.

## Before saving

Reconcile the plan with the final decisions and the round-two feedback: every accepted plan-check point is either fixed in the plan or listed under open questions with a reason. Then write the final resolution to `$D/record.md`: what each agent conceded or held, and how each material objection was resolved.

## Final message

In `plan`: the outcome in a few sentences, the plan's path, and blockers or limits on the plan's review. Then stop. Do not begin implementing.

In `run`: say the plan is saved and where, then continue to the implementation stage without asking.
