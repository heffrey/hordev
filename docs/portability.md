# Claude Code and Codex portability

Maintain one `skills/` library. Use **agent** in shared prose and model roles
(**volume**, **bounded judgment**, **orchestration and QA**) for assignments.
Runtime adapters own tool calls, model aliases, context inheritance, concurrency
constraints and lifecycle details. Avoid `{{subagent||teammate}}` substitutions:
those words hide differences in messaging, resume and isolation capabilities.

## Codex launcher

With a compatible Codex CLI and Python 3.11+, install the local plugin once
(set `HORDEV_PYTHON` if `python3` resolves to an older interpreter):

```bash
/path/to/hordev/bin/hordev-codex --install
```

Setup uses Codex's native installer and saves the plugin in its user-level
registry/cache. Normal launches apply their isolation through CLI overrides.

Then run the repository's `bin/hordev-codex` from the target project. A project may
carry a thin wrapper that delegates to `$HORDEV_DIR/bin/hordev-codex`.
`HORDEV_DIR` selects a development checkout. Codex installs a native cached copy
of the shared library; rerun `--install` after editing or updating the checkout.
An enabled marketplace entry alone does not install a plugin. Normal launches
check installation instead of silently proceeding without Hordev.

The launcher keeps the user's Codex home, authentication, configuration and
permission boundaries. It selects Hordev through a local plugin marketplace.
Project instructions still apply. The default disables bundled skills, enumerated
user skill paths, and explicitly enabled local plugins, while retaining project
skills and Hordev. Managed or workspace-required sources remain enforced.
Set `HORDEV_CODEX_KEEP_USER_SKILLS=1` to retain normal user skills and plugins.
No user skills or settings are deleted.

Supported model choices come from your runtime. `HORDEV_MODEL` and
`HORDEV_EFFORT` override the orchestrator only when set. `HORDEV_VOLUME_MODEL`
selects cheap workers; `HORDEV_JUDGMENT_MODEL` optionally selects bounded review.
No premium service tier is forced. Explicit CLI arguments can override defaults.

## Lifecycle and state

Both runtimes load shared `using-hordev` plus their selected adapter at startup.
Codex uses `hooks/codex-hooks.json`; its wrappers select `HORDEV_RUNTIME=codex`.
Claude keeps `hooks/hooks.json`.

Codex requires review of new or changed hooks with `/hooks`. Until trusted,
read `$hordev:using-hordev` explicitly and invoke Reflect when new run-log entries exist.
Never pass a hook-trust bypass from the launcher. See the official
[hook lifecycle and trust documentation](https://learn.chatgpt.com/docs/hooks).

State stays user-level: Claude defaults to `~/.claude/hordev`; Codex defaults to
`${CODEX_HOME:-~/.codex}/hordev`. An explicit `HORDEV_HOME` selects another
user-level location or intentionally shares state. Prompts receive the resolved
path. Hook exports affect only that subprocess; native sessions and helper tools
must pass the resolved root/runtime/state values explicitly in each call. Helpers
are invoked by their absolute loaded package paths while the cwd remains the
consumer project. Proposals never go in the project's `.hordev/` directory.

Reflection discovers registered Git worktrees, including external directories,
and retains legacy `.claude/worktrees` discovery. New examples use
`.hordev/worktrees`. Worktrees of one repository count as one project for
convergence. Codex ignores inherited Claude project variables when selecting
its cwd; an explicit `HORDEV_PROJECT_DIR` still wins. Existing log-entry
deduplication and Stop recursion guards remain.

Racing uses only budget controls the active runtime actually exposes. If token
caps/usage are absent, equal scope/model/reasoning and supported time/turn bounds
replace an unenforceable token promise. QA goes to progress output; Reflect
finishes before the terminal response, including when Stop hooks are untrusted.

## Keeping the library portable

Run `bash scripts/check-portability.sh` after each instruction pass. It checks
all shared Markdown, including supporting references, for model aliases, concrete
runtime tool calls, hardcoded Claude paths, unsupported context assumptions and
unresolved terminology templates. Add a regression case when a new failure class
is found. Runtime-specific occurrences in adapters and implementation wrappers
are expected. A clean scan complements behavioral testing; it cannot replace it.

Use `bash tests/run.sh` for hooks, scripts and launcher fixtures. Validate changed
skill frontmatter and exercise realistic workflows in a fresh context. Test both
runtimes after changing shared behavior. Inspect a real Codex prompt without
model inference to verify actual loading as well as argument construction.

## Reducing permission prompts

Codex already has a reviewer agent for this: **Auto-review**, labelled **Approve
for me** in the app. Select it in the permission control for the current chat, or
launch the CLI with:

```bash
bin/hordev-codex --approve-for-me
```

Equivalent local settings are:

```toml
approval_policy = "on-request"
approvals_reviewer = "auto_review"
```

The reviewer sees the approval request and relevant context and decides whether
to allow it. Keep the sandbox boundary: Auto-review operates on actions that
need approval. For neighboring repositories intentionally in scope, add a
specific writable directory with `--add-dir /path/to/checkout`. Narrow saved
command rules can remove repeat prompts for established operations.

A custom `[auto_review].policy` is supported but replaces the complete default
policy; omitted rules disappear. Start with the built-in policy and tune only
after observing repeated false positives. Managed policy takes precedence.
Hook trust is separate and still needs review. The launcher does not enable
Auto-review or change permission settings by default. See
[Auto-review](https://learn.chatgpt.com/docs/sandboxing/auto-review) and the
[configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference).
