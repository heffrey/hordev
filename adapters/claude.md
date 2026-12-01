# Claude Code adapter

Read this with `using-hordev` when running in Claude Code. Shared skills describe
roles; this adapter supplies the runtime mechanics.

- Load a skill with the Skill tool when available, or read its `SKILL.md` and
  supporting files from the plugin root. Pass relevant text to dispatched agents.
- Dispatch with `Agent`. Map **volume** to `model: "haiku"`, **bounded judgment**
  to `model: "sonnet"`, and keep **orchestration and QA** on `opus`. Honor the
  user's model choices and runtime constraints when they override these defaults.
- Give each agent a complete task, absolute worktree path, owned files, acceptance
  checks and required report. Do not rely on inherited conversation context.
- Keep running agents within the runtime's available slots. Independent tasks may
  share a track's worktree only when file ownership is disjoint.
- Agents must not call `EnterWorktree` or change the session's isolation. The
  orchestrator creates worktrees before dispatch. A dedicated `Agent` call with
  `isolation: "worktree"` can isolate competing candidates when supported.
- Use supported messaging/resume tools when useful; fresh agents remain the
  preferred retry for an independent failed attempt.
- Racing uses equal supported budgets. Inspect the available agent tool; do not
  assume token caps or usage are exposed. When they are absent, keep scope,
  model/reasoning and supported turn or time bounds equal and disclose estimates.
- Give the QA report as a progress message, run Reflect before ending the turn,
  and summarize both in the terminal response. Use a final-only response surface
  by completing Reflect first; do not rely on a later hook to finish required work.
- `SessionStart` loads the entrypoint and this adapter. `Stop` triggers reflection
  when a log gains entries and guards against recursive continuation.
- Resolve the user-level state directory as `${HORDEV_HOME:-$HOME/.claude/hordev}`.
  In each helper shell call, export `HORDEV_RUNTIME=claude`, this resolved
  `HORDEV_HOME`, and `HORDEV_ROOT` from the loaded plugin path. Hook exports do
  not propagate back to the agent's tool environment. Include these resolved
  values in worker prompts, and invoke helpers by absolute path.
  Proposals go in `$HORDEV_HOME/proposed-amendments.md`, never a project directory.

Runtime adapters explain mechanics; they do not expand authorization or override
project instructions, permission boundaries, or explicit user choices.
