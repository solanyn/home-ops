---
name: coding-workflow
description: "Composed coding workflow using Hermes skills + OpenCode: Plan → Execute → Debug → Review → Simplify. Use when tackling any coding task that benefits from structured approach."
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
    hermes:
        tags: [Coding, Workflow, OpenCode, Planning, Debugging, Review]
        related_skills:
            [opencode, plan, systematic-debugging, spike, simplify-code, requesting-code-review]
---

# Coding Workflow

Composed workflow using Hermes skills + OpenCode. Each step maps to a skill.
Hermes orchestrates, OpenCode executes.

## When to Use

- Any coding task that benefits from structured approach
- Feature implementation, refactoring, bug fixing
- Tasks where you'd otherwise jump straight to coding

## Don't Use For

- Trivial one-line fixes (just fix it)
- Pure research/exploration (use session_search or web tools)
- Tasks that don't involve code

## Workflow

```
Spike (optional) → Plan → Execute → Debug → Review → Simplify
```

### Step 0: Spike (Optional)

For risky or unclear tasks, validate the idea first:

```python
skill_view(name="spike")
```

Throwaway experiment. If it works, proceed to Plan. If not, you've saved
hours of building the wrong thing.

### Step 1: Plan

```python
skill_view(name="plan")
```

Write a detailed implementation plan to `.hermes/plans/YYYY-MM-DD_HHMMSS-<slug>.md`.

Plan includes:

- Goal and context
- Step-by-step tasks with exact file paths
- Code snippets where helpful
- Tests and verification steps
- Risks and open questions

The plan should be comprehensive enough that an implementer with zero
context can follow it.

### Step 2: Execute

For cross-repository migrations, establish ownership before editing: keep application source/build/image rules with the source repository, keep deployment/routing/DNS manifests with the GitOps repository, and leave unrelated worktrees and changes untouched. Before mirroring a community deployment, inspect its exact current manifests and history; distinguish the app-specific topology from the repo's broader infrastructure, and do not infer that a database is shared merely because the operator runs a shared cluster elsewhere. Ask one concise clarification if the user's topology decision is ambiguous, then make the working branch reflect that decision consistently across CRs, namespaces, secrets, endpoints, routes, and Flux dependencies. Prefer a directly-built immutable OCI image over publishing a bundle that another repository must download when the source repository already owns a Bazel build graph. Audit runtime features such as Pages Functions, redirects and well-known files before replacing a hosted platform with a static server; an image containing only `dist` cannot reproduce server-side functions.

For controller-ownership migrations, establish the live owner and reconciliation boundary before editing: preserve the existing workload identity, migrate all required deployment, secret, route, storage and monitoring fields into the new CRs, remove the old owner in the same GitOps change, and dry-run against the specific child Kustomization rather than the root. A root-level dry-run can falsely report unrelated resources for deletion. Do not leave two controllers managing the same Deployment or Service, and do not call a partial draft deployable.

Load the OpenCode skill and hand the plan to OpenCode. Load the OpenCode skill and hand the plan to OpenCode. For a multi-step project, prefer one persistent project-scoped session on the user's existing OpenCode v2 server (Mac or in-cluster) across related tasks; do not launch a new server/session from the coordinator pod when the user has asked to use existing servers. Verify server/API auth, existing session identity, repo path, branch/worktree and dirty state before sending work; resume only a session whose repository context is confirmed. Do not attach a project task to a generic or stale session merely because its title sounds relevant. Reuse the persistent session for iterative project work; use one-shot runs only for self-contained tasks that do not depend on accumulated context.

```python
skill_view(name="opencode")
```

**One-shot (simple tasks):**

```bash
opencode run 'Follow the plan at .hermes/plans/2026-08-08_120000-add-auth.md'
```

**Interactive (complex tasks):**

```python
terminal(command="opencode", workdir="~/project", background=true, pty=true)
process(action="submit", session_id="<id>", data="Implement the plan at .hermes/plans/...")
```

**Attach to Mac session (continuity):**

```bash
opencode run --attach http://192.168.10.30:4096 'Continue the task from the plan'
```

### Step 3: Debug

If things break:

```python
skill_view(name="systematic-debugging")
```

4-phase approach:

1. **Reproduce** — make the failure happen reliably
2. **Hypothesize** — form theories about root cause
3. **Test** — validate each hypothesis
4. **Fix** — implement the minimal fix

Delegate the fix to OpenCode:

```bash
opencode run 'Debug: <description of failure>. Fix root cause.'
```

### Step 4: Review

Before pushing:

```python
skill_view(name="requesting-code-review")
```

Pre-commit review: security scan, quality gates, auto-fix. Run the
review, fix issues, then push.

### Step 5: Simplify

After the code works and passes review:

```python
skill_view(name="simplify-code")
```

3-agent parallel cleanup of recent code changes. Reduces complexity,
improves readability, removes dead code.

## Pitfalls

- **Skipping Plan.** Jumping straight to Execute causes rework. Even a
  5-minute plan saves 30 minutes of coding wrong.
- **Over-planning.** Don't spend hours on a plan for a 10-minute task.
  Match plan depth to task complexity.
- **Not reading the plan.** OpenCode needs the full plan path. Don't
  summarize — give it the file.
- **Forgetting Review.** Code that works isn't code that's done. Always
  review before pushing.
- **Skipping Simplify.** Working code accumulates complexity. The simplify
  step keeps the codebase healthy.
- **MiniMax M3 timeouts.** The default OpenCode model may hang on simple
  tasks. Fall back with `--model litellm/oc-mimo-v2.5`.
- **OpenCode attach timeouts.** The Mac server may timeout on long tasks.
  Use `--format json` for machine-readable output.
- **Board issues are updated, not completed.** Move an issue to the Done column with `itsaplan-mcp-productivity_update_issue`; there is no `complete` subcommand. See the `itsaplan-board` skill for project keys and columns.
- **Completed is not verified.** Read the task result, run summary, attachments, and relevant tail of the worker log; classify the deliverable as live implementation, verified research, design-only, or unverified before reporting it. Keep task identity and completion state separate from claims: a print job accepted by a device proves submission, not physical output; a different implementation path does not prove the requested service works.
- **Provider failures need a circuit breaker.** Pause and requeue affected work after a persistent provider 4xx/restriction; fix or switch the route and probe the exact completion/tool-call path before releasing more workers.
- **OpenCode API messages often return empty.** The `/session/<id>` endpoint returns metadata but messages may be empty. Workarounds: check git diff in working directory, use SDK wrapper `scripts/opencode-sdk.mjs get-messages <sessionId>`, or check `time.updated` for activity.
- **Can't inject context into existing OpenCode sessions.** Prepare context as a file and use `--file` flag when starting, or send as follow-up message via POST to `/session/<id>/message`.
- **Search broadly for OpenCode sessions.** Similar titles exist (e.g. "Headless Game Streaming" vs "Headless Sunshine Game Streaming"). Present all matches, don't stop at first hit.

## Board Coordinator Pattern (It's a Plan)

Hermes uses the self-hosted It's a Plan board at https://plan.goyangi.io through the `productivity` MCP server. Do not use the retired Hermes Kanban toolset or the `hermes kanban` CLI; the board and its tools are the single tracking surface.

Choose board work or direct OpenCode delegation by task shape: create a board issue for tracked, queued work with explicit acceptance criteria; use a direct persistent OpenCode project session when tasks are iterative and benefit from accumulated context; use one-shot runs only for genuinely bounded work the coordinator manages synchronously. Evaluate dispatched-worker value from verified artifacts and lifecycle reliability, not issue counts or claimed completion alone. Only route an issue to OpenCode when it has an explicit eligibility marker and a verified adapter that preserves issue identity, logs, worktree isolation and coordinator verification. The preferred end state is an isolated, reviewable change; delegation is not permission to merge or mutate live infrastructure.

When using a persistent OpenCode server as a worker, first verify the current repo origin/branch/dirty state, the server API/auth path, and whether its actual pod workspace contains the repo and required tools. A local clone or prepared ConfigMap is not pod access. Avoid presenting setup as complete until the workspace mount, task toolchain and a harmless end-to-end task are verified.

For GitOps implementation, pull or fetch and fast-forward from the target branch before editing; Andrew explicitly expects the latest main baseline first. Inspect dirty state and preserve unrelated work, using an isolated worktree when the shared checkout is dirty. Present the exact proposed scope and material risks up front; after Andrew approves and concerns are resolved, proceed through checks and the authorized push/merge without another redundant approval prompt. Treat pushing and deploying/reconciling as separate authorizations unless both are explicitly included. If OpenCode runs with global `permission: allow`, account for that as broad tool autonomy: constrain its mounts, credentials and network at runtime, and independently verify the diff before delivery. For board integration, keep the issue authoritative and require explicit per-issue opt-in, idempotent create/update/comment handling, issue-isolated worktrees and coordinator control of consequential GitOps actions.

For reference repository checkouts, group multiple branches/worktrees by their Git remote before treating a directory name as a repository; confirm with `git remote get-url origin`, branch and commit. Do not invent a repository purpose from its checkout-directory name.

**When to use:**

- Research tasks with a concrete repository/documentation deliverable
- Multi-file coding or GitOps changes
- Migrations that follow a known pattern
- Any task where you want the agent to work independently

**Coordinator workflow:**

1. Choose the project: `HOMEOPS` for cluster, GitOps, storage and network work; `CRON` for scheduled jobs and notification pipelines; `HOBBY` for side builds; `INTAKE` for unsorted requests. Resolve columns with `itsaplan-mcp-productivity_get_project` before creating anything.
2. Create the issue with explicit scope, acceptance criteria, exact validation and a no-live-mutation boundary: `itsaplan-mcp-productivity_create_issue` with `projectKey`, the `Todo` column id, a title and a markdown description.
3. Add the detailed reprompt as a comment: `itsaplan-mcp-productivity_add_comment` with goal, paths, verification, pitfalls and the PR requirement.
4. Assign coding work to the `tinker` profile and move the issue to `In Progress` with `itsaplan-mcp-productivity_update_issue`. Use other profiles only for genuinely non-coding work.
5. Isolate repository-writing workers with a task worktree or branch when another worker or the coordinator may edit the same checkout, when tasks run concurrently, or when rollback/review needs a clean diff. Read-only research does not need a worktree. For one short, exclusive edit in a dedicated checkout, a worktree may add needless overhead; check the repo and active-worker state first.
6. Choose the delivery path by risk: use a PR for shared, production-sensitive, multi-file or CI-gated changes; a small isolated change may be committed directly when the repository workflow and user authorization allow it. A board assignment alone does not authorize pushing, merging, or applying live infrastructure changes. Do not impose PRs mechanically on docs/research or low-risk work.
7. Set `max_spawn`, per-profile concurrency, runtime and retry limits before releasing a batch; queued work is not permission to run every expensive worker concurrently.
8. Treat a persistent provider error as a circuit-breaker condition: pause/requeue affected issues, fix or switch the route, then run one representative completion and tool-call probe before resuming the batch. For a worker auth failure, compare credentials without printing them: validate ExternalSecret readiness, pod Secret value metadata (length/prefix/hash), generated root and profile `.env` key names, and the profile's `${ENV_VAR}` references. In multiplexed gateways, secondary profiles must resolve their own scoped secrets and cannot borrow the default profile's ambient env. Check the worker's exact profile and config-resolution path before changing credentials.
9. For changes that go through review, run repository validation, request the configured review, and open/update a PR; require human review before merge. For database-backed GitOps changes, establish the intended database topology first (dedicated vs shared) and mirror the reference's topology only when that is the agreed choice. Inspect current app-specific manifests, not just a repo-level database inventory. Keep CNPG artifacts non-duplicated and aligned with the intended layout: `cluster.yaml`, `database.yaml`, `databaserole.yaml`, and ExternalSecrets should each have a clear owner; separate files when matching the reference uses that organization. Ensure role Secrets are created in the same namespace the CNPG cluster watches, and app connection credentials/URIs point to the right service. For shared CNPG, verify every CNPG Database and DatabaseRole `spec.cluster.name`, Flux target namespace for CRs and password Secrets, app connection URIs, and network-policy egress against the actual shared cluster/service. Confirm access through the Kubernetes configuration, not Talos: Talos credentials are unnecessary for CRD/API validation. If the standard repository render wrapper invokes `talosctl config info`, inspect its bootstrap just recipes and rendered config inputs before concluding Talos access is required; an empty local `talosconfig` can break only that wrapper. Render the exact child Kustomization and inspect rendered CR kinds, namespaces, cluster names, generated Secret namespaces, bootstrap credentials, and app service references; a successful parent render alone is insufficient. Community examples establish patterns, not facts about our live cluster or a migration history. Check for duplicate HTTPRoutes when the Helm chart can generate one; disable one owner if a standalone route is needed for annotations. If wrapper/live validation is unavailable, report the limit honestly. Convert actionable findings into bounded follow-up work; never let reviewer and repair worker create an unbounded self-approving loop.
10. Verify results with `itsaplan-mcp-productivity_get_issue_by_number` or `list_issues`, the issue comments, the worker run outcome, attachments/logs, and when applicable the remote branch/PR, CI and review output before moving the issue to `Done` with `update_issue`. Preserve unrelated edits in shared checkouts. For board batches, refresh Todo/In Progress state and prior failures first; inspect parent links and never bypass unresolved dependencies just to occupy workers. After dispatch, confirm an actual spawned run, then inspect terminal outcome, logs and artifacts; independently rerun claimed tests against durable source because summaries and attachments can disagree with the current code. If iteration limits repeatedly consume an issue, split the remaining checks into a bounded continuation instead of rerunning unchanged scope. Before dispatching a test, inspect its exact issue contract and verify the assigned profile can resolve each requested skill; a shared skill existing on disk does not prove it is discoverable by that profile. Use one tiny no-skill control and one isolated requested-skill probe to distinguish runtime/provider failures from skill discovery, then inspect terminal worker status and logs; spawn/claim alone is not a successful test. If credentials fail, stop retries and diagnose profile-scoped secret resolution before changing auth.

**Reprompt best practices (what goes in the comment):**

- **Goal** — what to accomplish
- **Exact file paths** — where to make changes
- **Reference repos** — joryirving/home-ops, etc.
- **Verification** — how to test success
- **Pitfalls** — known issues to avoid
- **API keys** — where they're stored (1Password paths)

**Example:**

```
DEPLOY: Free game notifier with Pushover notifications.
- Image: ghcr.io/ctrl-research/free-games:v0.0.5
- Scrape Epic (weekly Thu), Steam (daily), Twitch Drops
- Send to Pushover via HTTP API (not Discord webhook)
- Deploy as Deployment (has built-in cron) in default namespace
- Store dedup state in PVC
- Test: does it detect current free games?
```

## Model Selection

- **Default:** `opencode-go/gpt-5.6-luna` (GPT-5.6 via OpenCode Go, 2x usage)
- **Fallback:** `litellm/oc-mimo-v2.5` (fast, cheap, proven working)
- **Attach to Mac:** Uses whatever model the Mac session was started with

## Infrastructure CI and secret-provider changes

For GitOps changes spanning public and private repositories, treat each checkout as an independent project: inspect its own tool manifest and dependency graph, and add/pin required render tools in that repository rather than assuming the sibling repo's mise config or tools apply. Validate the specific app path where possible, and report absent external Kustomization dependencies as a scope limitation rather than silently omitting them.\n\nFor home-ops GitHub Actions, inspect the complete trigger chain before changing credentials:

1. Search every workflow for `1password/load-secrets-action`, `OP_SERVICE_ACCOUNT_TOKEN`, Connect configuration and secret references.
2. Check whether Renovate runs in GitHub Actions or in-cluster. An in-cluster Renovate job can still trigger PR workflows and indirectly cause secret-provider traffic.
3. Verify the self-hosted runner scale set and its label before moving jobs. The runner must be able to reach the Connect endpoint.
4. Prefer the existing 1Password Connect path over shared service-account calls for high-volume PR checks. Keep `op://` references unchanged.
5. For `load-secrets-action`, configure Connect with `1password/load-secrets-action/configure@v4` and pass `connect-host` plus `connect-token`; do not set `OP_SERVICE_ACCOUNT_TOKEN` in the same job.
6. Separate cluster-side Connect from NAS-side doco-cd: do not deploy a second NAS Connect instance until the GHA pressure is relieved and doco-cd's remaining direct traffic is measured.
7. Verify repository variables/secrets (`OP_CONNECT_HOST`, `OP_CONNECT_TOKEN`), runner reachability and an actual PR workflow run. A local YAML diff is not end-to-end verification.

Use proven community patterns as references, especially Joryirving's in-cluster Renovate + Connect + self-hosted runner model. Record the exact repository path and runner label in a reference file when the architecture is non-obvious.

## Codex Harness Gate

When Codex is requested, install the CLI in the target pod/workspace rather than on a remote Mac unless explicitly asked otherwise. Verify the binary with `codex --version`, then verify its authentication path with a harmless read-only `codex exec` probe before delegating repository changes. A successful npm install is not successful harness setup if the CLI returns an authentication error. Never copy credentials into command output or commit them; use the pod's managed secret/auth mechanism.

When a task is a small, explicit GitOps change and the user authorizes direct delivery, a focused clean `main` clone can be appropriate: verify remote HEAD and existing dirty checkout first, stage only intended files, run repository hooks, commit, push, then verify remote state. Do not overstate completion: report blocked render gates and failed push separately; an unpushed local commit is not delivered.

## Integration Plugins and Long-Lived Gateways

For a plugin that extends an existing gateway or adapter (especially a stateful encrypted transport):

1. Inspect the installed runtime source before writing integration code. Confirm the plugin manifest format, `register(ctx)`/`register_tools(ctx)` lifecycle, `PluginContext.register_tool()` signature, toolset filtering, the live-runner accessor, adapter map key, event-loop ownership, and the exact adapter method signatures.
2. Reuse the live adapter and its persisted state. Do not create a second client, REST proxy, crypto store, device, or background connection when the host process already owns those resources.
3. Keep the plugin in the image’s supported discovery path. For bundled directory plugins, set `HERMES_BUNDLED_PLUGINS` to a directory containing the plugin and copy both its manifest and package into the image; copying a Python file somewhere arbitrary does not register it.
4. Keep privileged tools in a dedicated toolset and explicitly enable that toolset only on the intended gateway/profile. Do not expose a generic send or admin tool globally.
5. Pass the smallest useful interface through the adapter. For Matrix room operations, use the adapter’s native `create_room`, `invite_user`, and `send` methods; pass thread metadata using the adapter’s confirmed key (`thread_id`), not a guessed field.
6. Verify in stages: compile/import the plugin, run plugin discovery and tool-registration checks against the target Hermes version, build the image, inspect the built image’s plugin path, deploy it, then perform an encrypted application-layer create/list/invite/send test and verify the resulting event or reply. Do not call a feature complete until the final live operation succeeds.

Avoid guessing internal accessors or coroutine-loop details. If the target runtime does not expose a supported accessor, stop and inspect a real adapter integration (for example an existing platform plugin) before choosing a fallback or patching the host package.

## Repository Cleanup and State Transitions

For cleanup edits, confirm whether each script is referenced by a manifest, scheduler, entrypoint, or import before deleting or simplifying it. Before removing side effects from an event handler, trace the full lifecycle: what state is persisted, what guarantees downstream processing, and whether failures or timing gaps cause work to be marked complete prematurely. If state is marked handled before downstream completion is observed, preserve retryability or add verified completion tracking. Test the lifecycle boundary, not just function syntax.

Before committing, stage only intended paths, run relevant project tests and hooks, inspect commit author metadata, and verify the pushed remote ref. Preserve unrelated dirty changes; a passing diff check is not a substitute for project validation.

## Python Projects on Andrew's Macs

For Python scripts or project dependencies in Andrew's nix-darwin repositories, prefer `uv` over adding individual Python packages to the Nix system package set. Nix may provide the `uv` executable; declare project dependencies with `pyproject.toml` and a committed `uv.lock`, and run through `uv run`/`uvx` as appropriate. Keep Nix responsible for system-level tools. Evaluate and build changes on the target Mac/flake, not only on the Linux coordinator; target platforms can expose dependency packaging failures. See the Playwright setup notes in the relevant project reference when needed.

## Verification

After the workflow completes:

- Validate generated configuration with the repository's real renderer or CI-equivalent tool, not only a YAML parser; validate OCI targets with Bazel before publishing.
- Treat each repository as an independent delivery: stage exact files, commit separately with repository-appropriate conventional messages, push each remote and verify the remote commit/ref. Do not report a push as successful when the command failed authentication or returned a non-zero status.
- Preserve unrelated dirty changes, especially changes owned by another worktree or migration; inspect status before and after the task and use explicit paths with `git add`.
- For GitOps migrations, reconcile the relevant source after push and verify the rendered workload, rollout, service endpoints, route, DNS record and externally visible URL. Keep the old provider/custom domain until the replacement is proven end-to-end.
- All tests pass
- Code compiles/builds
- No new warnings or lint errors
- Plan's verification steps are satisfied
- Review found no critical issues
- Integration plugins pass live end-to-end verification, not merely import or HTTP health checks
- For CI secret-provider changes, a real workflow run confirms Connect authentication and secret resolution
