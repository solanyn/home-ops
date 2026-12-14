---
name: sdlc-review
description: Independently review an It's a Plan issue handoff and route the verified outcome on the board.
version: 2.0.0
author: Jakub Wolniewicz (@frizikk) + Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
    hermes:
        tags: [board, itsaplan, review, quality, verification]
        category: devops
---

# SDLC Review

Independently verify work handed from an implementation run to review on the It's a Plan board, then approve it, request changes, or escalate. The board replaces the retired Hermes Kanban toolset; use the `itsaplan-mcp-productivity_*` MCP tools and never `kanban_*` or `hermes kanban`.

For automated status notifications outside a review run, read the live issue and its comments before responding; do not treat a repeated failure alert as a new request. This skill reviews the deliverable and its evidence; it does not take over the implementer's work.

## When to Use

Use this skill when an issue in `In Progress` carries a comment stating the work is ready for review and needs an independent verdict before it can move to `Done`.

Do not use it for a separate downstream issue. A downstream issue is ordinary implementation work with a review-oriented specification and completes through its own lifecycle.

## Prerequisites

- The issue identifier (`projectKey` plus number) and its project.
- Board tools: `get_project`, `get_issue_by_number`, `list_issues`, `add_comment` and `update_issue`.
- Workspace access through `read_file`, `search_files` and `terminal` when the deliverable is code.
- The original description, acceptance criteria, handoff comment and prior review comments must be read before choosing a verdict.

## How to Run

Start with `get_project` for column ids, then `get_issue_by_number` for the issue and its comments, before inspecting files or choosing a verdict.

1. Read the issue description and the latest review-ready comment.
2. Inspect the actual deliverable and run relevant verification.
3. Choose exactly one verdict: approve, request changes, or escalate.
4. Record concrete evidence in a comment, then make the matching column change.

## Quick Reference

| Verdict         | When                                                  | Final action                                                          |
| --------------- | ----------------------------------------------------- | --------------------------------------------------------------------- |
| Approve         | Acceptance criteria and verification pass             | `add_comment` with evidence, then `update_issue` to the `Done` column |
| Request changes | Correctable implementation defects remain             | `add_comment` with findings, leave in `In Progress`                   |
| Escalate        | A human decision or external prerequisite is required | `add_comment` naming the blocker, leave in `In Progress`              |

There is no separate review or blocked column. A review request, a changes request and an escalation are all comments on an issue in `In Progress`. The reviewer identity is recorded in the comment; a re-review returns to the same reviewer when the issue is re-submitted.

## Review Lenses

Vary how you look at the work on each round instead of repeating the same inspection. Decorrelated lenses catch different defect classes: a cold read of the artifact surfaces design and correctness problems that the implementer's narrative would have framed away, execution surfaces claims that do not reproduce, and a strict contract audit surfaces quiet scope drift. Repeating the round-1 lens on round 3 mostly re-finds what round 1 already found.

Determine the current round by counting prior "changes requested" comments on the issue. The current review round is that count plus one.

| Round | Lens      | How to apply it                                                                                                                                                                                 |
| ----- | --------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1     | Artifact  | Read the diff or deliverable cold, before the implementer's summary. Form an independent judgment, then compare it against the handoff comment and investigate every mismatch.                  |
| 2     | Execution | Check out the work and actually run it via `terminal`: build, test, and exercise the reported behavior yourself. Verify each handoff claim empirically instead of re-reading the artifact.      |
| 3+    | Contract  | Re-read the ORIGINAL issue description and acceptance criteria, then audit the deliverable strictly against them. Also verify that every item from every prior changes request actually landed. |

The baseline duties in the Procedure section still apply on every round; the lens sets which inspection you lead with and weight most heavily.

### Lens variation for ad-hoc review fan-outs

The same principle applies outside the board review lane. When spawning multiple parallel reviewers via `delegate_task`, give each reviewer a different lens - one diff-only brief, one full-context brief, one checkout-and-run brief - rather than identical briefs. Identical briefs produce correlated verdicts and duplicate findings; varied briefs cover more defect classes for the same review spend.

## Procedure

### 1. Orient from the durable issue record

For a status notification, call `get_issue_by_number` first, then inspect the already-existing related issues and their comments before deciding whether anything is needed. Never create a duplicate issue merely because an alert repeated. Treat the issue description and comments as durable context: do not ask the user again for a scope decision already recorded, and do not confuse an authorized scope boundary with repository evidence needed to derive implementation details. If the issue requires evidence that the available sources cannot establish, state that the acceptance condition is unsatisfied; do not reinterpret an authorization as proof, or keep asking the same scope question. If the recorded user boundary and a candidate conflict, preserve the explicit boundary and reject the candidate as-is. If the same blocker has already been verified and no new evidence or prerequisite change exists, do not re-dispatch, re-specify, or repeat status comments just to answer another alert. Record the blocker and exact resumption condition once on the issue. Re-check state before describing work as active, complete, approved or deployed.

For review handoffs, call `get_issue_by_number` and identify:

- the original description and acceptance criteria;
- the latest implementation summary and structured metadata;
- changed files, commit identifiers and test evidence;
- comments and decisions from earlier runs;
- findings from prior review rounds.

Treat the handoff as a claim to verify, not as proof that the work is correct.

### 2. Compare requested behavior with delivered behavior

Map every acceptance criterion to concrete implementation or output evidence. Note omissions, changed semantics and unrelated scope before deciding whether to run deeper checks.

For code work:

1. Use `read_file` and `search_files` to inspect the changed paths and their callers.
2. Use `terminal` to inspect the diff and run the project's existing focused tests, lint, type checks or build commands.
3. Exercise the reported failure path and at least one ordinary control path when practical.
4. Check error handling, edge cases, concurrency boundaries, data preservation, security boundaries and cross-platform behavior relevant to the change.
5. Confirm that tests assert behavior rather than merely snapshotting source text or constants.

For non-code work:

1. Inspect the complete deliverable rather than only its summary.
2. Check correctness, completeness, formatting and provenance.
3. Validate referenced URLs or external facts with the appropriate native tools when they affect the verdict.

### 3. Choose one verdict

#### Approve

Approve only when the acceptance criteria are satisfied and the evidence is sufficient. First record the evidence:

```text
itsaplan-mcp-productivity_add_comment(
    issueId=<issue id>,
    body="Reviewed and approved. Verified: <checks, artifacts, commands>"
)
```

Then move the issue to `Done`:

```text
itsaplan-mcp-productivity_update_issue(
    projectKey="<project>",
    issueId=<issue id>,
    columnId=<Done column id>
)
```

Include the exact checks that passed and any bounded caveat that does not block acceptance.

#### Request changes

Use this for specific, correctable defects. Record actionable findings and leave the issue in `In Progress`:

```text
itsaplan-mcp-productivity_add_comment(
    issueId=<issue id>,
    body="Changes requested:\n1. <file or artifact + defect>\n2. <required correction>"
)
```

State where the defect is, how it reproduces, why it violates the issue and what minimum outcome would resolve it. Do not move the issue; the implementer picks it up from the same place.

#### Escalate

Use escalation only when the reviewer and implementer cannot resolve the problem without a human decision or external prerequisite:

```text
itsaplan-mcp-productivity_add_comment(
    issueId=<issue id>,
    body="Escalation: <decision or prerequisite required>. This issue stays In Progress until it is resolved."
)
```

Explain the blocked decision and the smallest information needed to continue. The board has no Blocked column, so the comment is the durable block record.

### 4. Preserve role separation

Do not edit the implementation while acting as reviewer. Request changes and let the implementer produce the next candidate; then independently verify that candidate in the next review run.

## Pitfalls

- **Rubber-stamping:** A passing handoff comment is not independent evidence.
- **Reviewer implementation:** Editing the deliverable hides ownership and weakens the re-review boundary.
- **Vague findings:** "Needs work" does not give the implementer a reproducible correction target.
- **Style-only blocking:** Do not request changes for preference-level nits when behavior and repository standards are satisfied.
- **Skipping prior rounds:** Re-review must confirm both the requested corrections and preservation of previously passing behavior.
- **Wrong column:** Request-changes and escalation stay in `In Progress`; only an approval moves the issue to `Done`.
- **Completing without evidence:** Every approval comment must name the checks or artifacts actually inspected.
- **Conflating workflow gates:** An approved issue is not a commit, push, Flux reconciliation or deployment; report those as separate states and act only when authorized.
- **Treating notifications as current truth:** Automated alerts can be delayed or repeated; use the board issue and latest run state as authoritative for deciding what to do.

## Verification

Before submitting the verdict, confirm:

- [ ] The issue and its comments were read for the current round.
- [ ] Every acceptance criterion was mapped to evidence.
- [ ] The actual deliverable was inspected.
- [ ] Relevant focused checks were run or an explicit reason was recorded when execution was impossible.
- [ ] Prior requested changes were re-tested on re-review.
- [ ] Unrelated regressions and scope changes were considered.
- [ ] The verdict uses exactly one terminal action.
- [ ] The comment contains concrete, non-secret evidence.
- [ ] No implementation files were edited by the reviewer.
