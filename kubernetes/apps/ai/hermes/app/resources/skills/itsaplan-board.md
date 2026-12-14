---
name: itsaplan-board
description: Track Hermes work on the self-hosted It's a Plan board using the productivity MCP tools. Use instead of the retired Hermes Kanban toolset for projects, issues, comments and review handoffs.
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
    hermes:
        tags: [board, itsaplan, planning, tracking, review]
        category: productivity
---

# It's a Plan Board

Hermes tracks work on the self-hosted It's a Plan board at <https://plan.goyangi.io>, reached in-cluster through the `productivity` MCP server. The retired Hermes Kanban toolset is not available; do not call `hermes kanban` or the `kanban_*` tools.

The board is the single durable record for queued work. Deployment state, PR state and issue state are separate facts: moving an issue to Done does not mean a change was merged, reconciled or deployed.

## Projects

Resolve the project before creating anything with `itsaplan-mcp-productivity_list_projects`:

| Key       | Purpose                                                              |
| --------- | -------------------------------------------------------------------- |
| `HOMEOPS` | GitOps cluster changes, apps, storage, backups and network           |
| `CRON`    | Scheduled jobs, notification pipelines and their migrations          |
| `HOBBY`   | Game library, agent experiments and side builds                      |
| `INTAKE`  | Unsorted requests and history carried over from the old Kanban board |

Every project currently uses the columns `Backlog`, `Todo`, `In Progress`, `Done` and `Canceled`, but column ids differ per project. Always read them with `itsaplan-mcp-productivity_get_project` instead of hard-coding an id.

## Core tools

All tool names carry the `itsaplan-mcp-productivity_` prefix.

- `get_current_user` - the board identity to use for "me" or "mine".
- `list_projects` / `get_project` - projects, columns, labels, issue types and assignees.
- `create_issue` - requires `projectKey`, `columnId` and `title`; description is markdown.
- `list_issues` / `search_issues` / `get_issue_by_number` - read and filter issues.
- `update_issue` - move columns, change priority, assignee, dates and other fields.
- `add_comment` - durable notes; `replyToId` replies to an existing comment.
- `discover` / `execute_read` / `execute_write` / `execute_destructive` - reach tools outside the 13-tool catalog, including deletes.

## Workflow

1. Select the project, then call `get_project` and note the `Todo`, `In Progress` and `Done` column ids.
2. Create the issue in `Todo` with scope, acceptance criteria, exact validation and a no-live-mutation boundary in the description.
3. Put the working brief in a comment: goal, file paths, verification, pitfalls and whether a PR is required.
4. Move the issue to `In Progress` with `update_issue` when work actually starts.
5. Record progress and evidence as comments; never rely on a status change alone as evidence.
6. Move to `Done` only after the acceptance criteria and verification are confirmed. Use `Canceled` for work that will not be done.

## Review lane

There is no separate review column. A review request is an issue in `In Progress` with a comment that states the work is ready for review, what changed and what was verified. The reviewer reads the issue and comments, inspects the deliverable independently, then either:

- approves by moving the issue to `Done`, or
- requests changes with an actionable comment and leaves the issue in `In Progress` for the implementer.

Escalations stay in `In Progress` with a comment naming the decision or prerequisite required; the board has no Blocked column.

## Scheduled work

Recurring jobs belong in `CRON`, and their schedule lives in Hermes cron (`hermes cron list|create|edit`); an issue is the record of intent, not the scheduler. Record the job name or id in the issue body so the two can be matched, and check `hermes cron runs <id>` before claiming a scheduled job fired.

## Pitfalls

- Do not create a second issue because an alert repeated; read the existing issue and latest comment first.
- Do not invent a project key or column id; read them from the board.
- WIP limits are enforced: `create_issue` and `update_issue` return 409 `wip_limit_exceeded` when a hard limit is reached. Leave the issue where it is instead of bypassing the limit.
- Do not approve your own implementation. Review is a separate pass with independent evidence.
- Do not treat `Done` as deployed. Report merge, reconciliation and deployment as separate states.
