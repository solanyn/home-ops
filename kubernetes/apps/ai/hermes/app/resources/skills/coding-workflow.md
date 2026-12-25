---
name: coding-workflow
description: "Composed coding workflow: Plan → Execute → Debug → Review → Simplify. Use when tackling any coding task that benefits from a structured approach."
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux, macos, windows]
metadata:
    hermes:
        tags: [Coding, Workflow, Planning, Debugging, Review]
        related_skills:
            [plan, systematic-debugging, spike, requesting-code-review, kanban-backlog-operations]
---

# Coding Workflow

Composed workflow using Hermes skills and native tools. Each step maps to a skill.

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

Execute the plan with Hermes' own tools (`terminal`, `read_file`, `write_file`, `patch`, `search_files`). For independent workstreams, `delegate_task` subagents or the `subagent-driven-development` skill can run the work in parallel; keep the repository in an isolated worktree when concurrency or review hygiene requires it. Do not use OpenCode — it is not part of the cluster or Hermes' workflow.

Track queued or multi-step work on the Hermes Kanban board (`hermes kanban ...`, DB at `/opt/data/kanban.db`). Create a card with acceptance criteria, keep it updated as work proceeds, and complete it only after verification (`kanban-backlog-operations`, `kanban-worker-task-design`).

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

Fix the root cause yourself; keep the change minimal and re-run the reproduction.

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

- **Skipping Plan.** Jumping straight to Execute causes rework. Even a 5-minute plan saves 30 minutes of coding wrong.
- **Over-planning.** Don't spend hours on a plan for a 10-minute task. Match plan depth to task complexity.
- **Not reading the plan.** Keep the plan file open; give yourself or a subagent the full path rather than a summary.
- **Forgetting Review.** Code that works isn't code that's done. Always review before pushing.
- **Skipping Simplify.** Working code accumulates complexity. Check for dead code and needless abstraction before finishing.
- **Kanban cards are updated, not just completed.** A card's claimed completion is not evidence — check the artifact and state yourself.
- **Completed is not verified.** Read the task result, run summary, attachments, and relevant tail of the worker log; classify the deliverable as live implementation, verified research, design-only, or unverified before reporting it. Keep task identity and completion state separate from claims: a print job accepted by a device proves submission, not physical output; a different implementation path does not prove the requested service works.
- **Provider failures need a circuit breaker.** Pause and requeue affected work after a persistent provider 4xx/restriction; fix or switch the route and probe the exact completion/tool-call path before releasing more workers.

## Task tracking (Hermes Kanban)

Hermes Kanban is the primary task tracker: `hermes kanban` CLI against `/opt/data/kanban.db`. The `kanban` toolset is loaded only for dispatcher-spawned workers; as the coordinator use the CLI (`hermes kanban boards`, `create`, `show`, `assign`, `dispatch`). It's a Plan and its `productivity` MCP gateway are retired — do not call `itsaplan-*` tools or plan.goyangi.io. OpenCode is likewise retired from the cluster; do not use it or any OpenCode session.

For GitOps implementation, pull or fast-forward from the target branch before editing; inspect dirty state and preserve unrelated work, using an isolated worktree when the shared checkout is dirty. Push and deploy/reconcile are separate authorizations. For reference repository checkouts, group branches/worktrees by Git remote before treating a directory name as a repository.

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
