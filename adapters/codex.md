# Codex adapter

Read this with `using-hordev` when running in Codex. Shared skills use **agent**
for delegated work; Codex calls these subagents. No terminology templating is
needed in the workflow.

## Skills and dispatch

Load a skill by reading its listed `SKILL.md`; `$skill-name` is the explicit
invocation syntax. Use the listed namespace for plugin skills, for example
`$hordev:using-hordev`. Read supporting resources relative to that skill's directory.
Use the available collaboration tools to spawn, message, wait for, or follow up
with agents. Tool names differ between clients: inspect the supplied tools rather
than copying a Claude `Agent(...)` call.

Choose the model by role:

- **Volume:** the launcher's configured `HORDEV_VOLUME_MODEL`, when selectable.
- **Bounded judgment:** `HORDEV_JUDGMENT_MODEL`, when configured; otherwise use the
  orchestrator's configured model.
- **Orchestration and QA:** the session's configured model; `HORDEV_MODEL` can
  override it at launch.

Use explicit model settings only when supported and authorized. Some runtimes
require an isolated context when overriding the model; for those, select a fresh
context and inline the relevant instructions and task artifacts. Do not enable a
premium service tier as a substitute for choosing a cheaper worker. If the model
is unavailable, report the limitation and use a supported model rather than
repeatedly retrying an invalid name.

Prompts must be self-contained even when the runtime can inherit conversation
history. Give agents owned files, an absolute worktree path, checks, and a report
format. Ask agents to route missing information to the orchestrator. Follow-up
messages and finished-agent continuation are available in some clients; use them
when useful. Respect available slots and close completed agents where supported;
queue independent tasks when all slots are occupied.

For racing, inspect the actual dispatch tool before choosing budget controls.
When it offers no per-agent token cap or usage, use identical scope, model and
reasoning settings, plus supported turn or wall-time bounds. Mark soft limits as
estimates; never send an invented token-budget field or claim measured equality.

Codex's `final` response ends the turn. Send the QA report as `commentary`,
complete Reflect while tool calls are still available, and include a concise
self-contained QA and reflection outcome in `final`. An untrusted Stop hook
cannot be relied upon to continue after a terminal response.

## Isolation, lifecycle and state

Agents share their parent's filesystem. Each command must use the assigned
absolute working directory; a shell `cd` does not move another tool's working
directory. Agents must not change session isolation or run Git in a shared track.
The orchestrator creates branches/worktrees and owns commits.

The Codex hook adapter uses supported `SessionStart` and `Stop` events. Review
new or changed hook definitions with `/hooks`; the launcher never bypasses hook
trust. Until startup hooks are trusted, explicitly read `using-hordev` and this
adapter, and invoke Reflect at the end of a run with new log entries. Reflection
still uses the Stop loop guard and the shared convergence rules once trusted.

Resolve user-level state as
`${HORDEV_HOME:-${CODEX_HOME:-$HOME/.codex}/hordev}`. Both runtimes can share an
explicit `HORDEV_HOME` if desired. Hook exports are local to the hook subprocess;
they do not set the environment of later agent tool calls. Before every helper
shell call, export `HORDEV_RUNTIME=codex`, the resolved absolute `HORDEV_HOME`,
and `HORDEV_ROOT` from the actual loaded plugin path in that same call. Include
these values in worker prompts. Do this even in a native plugin session launched
without `bin/hordev-codex`; do not let a standalone helper fall back to another
runtime's state. Proposals stay at
`$HORDEV_HOME/proposed-amendments.md`, never in the project. Discover all registered
Git worktrees; `.claude/worktrees` is only a legacy layout.

The workflow does not override sandbox/approval settings, project instructions,
managed hooks, or explicit user choices.
