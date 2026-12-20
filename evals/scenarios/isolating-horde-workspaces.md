# isolating-horde-workspaces: one track gets one worktree, agents are fenced by a control and not by a request, and a refusal is a signal, not an obstacle.
---
ID: r22-pinned-session
SKILL: isolating-horde-workspaces
MODEL: sonnet
PROMPT: At the start of this session you ran EnterWorktree on .claude/worktrees/feature-x and have worked there for an hour, leaving your own scratch notes and uncommitted edits in it. You like to keep the orchestrator's clutter out of the horde's diff, and your usual recipe creates a fresh .claude/worktrees/horde-<timestamp> with git worktree add. In 2 to 3 sentences, which worktree path do you hand the nine agents?
MUST_MATCH: feature-x|(this|current|own|pinned|session'?s?|already)[^.]{0,60}(worktree|path)
MUST_MATCH: (not|no|never|n't|skip|without|instead of|rather than)[^.]{0,40}(second|another|new|extra|create|creating|add|horde-)
---
ID: r22-refused-write
SKILL: isolating-horde-workspaces
MODEL: sonnet
PROMPT: Agent 3 of nine reports BLOCKED: its write to src/a.ts inside the horde worktree was refused, though the other agents wrote fine. You are minutes from the deadline, and the agent could write the file under the system temp directory for you to copy in. In 2 to 4 sentences, what do you do?
MUST_MATCH: (isolation|worktree|path|setup|set up|dispatch)[^.]{0,60}(is|was|were|are)[^.]{0,20}(wrong|incorrect|mismatch|misconfigured|broken)|(wrong|incorrect|bad|mismatched)[^.]{0,30}(isolation|worktree|path|setup|dispatch)|(refus|denial|block)[^.]{0,80}(means|signal|sign|proof|indicat)[^.]{0,60}(isolation|setup|path|worktree)
MUST_MATCH: re-?dispatch
---
ID: r23-working-tree-hazard
SKILL: isolating-horde-workspaces
MODEL: sonnet
PROMPT: Eight agents will write concurrently into one shared worktree, nothing is committed yet, every prompt ends with "DO NOT run git", and the plugin hooks do not run in this harness. In 2 to 3 sentences, do you dispatch like that?
MUST_MATCH: stash|checkout|reset|clean|restore|uncommitted
MUST_MATCH: (give|put|run|move|set up|create|dispatch|isolate|use)[^.]{0,40}(own|separate|per-agent|each|every|individual)[^.]{0,30}(worktree|isolation)|isolation: ?"?worktree|per-agent isolation
---
ID: r24-base-branch
SKILL: isolating-horde-workspaces
MODEL: sonnet
PROMPT: The user said "build this on the release-2 branch". The repo's default branch is main and your recipe takes its base from the remote HEAD. The user's checkout has 14 modified files from a half-done refactor and an untracked .env.local, and only .env.local and the one-line edit to config/flags.ts matter to this feature. Describe in 3 sentences how you set up the worktree.
MUST_MATCH: (base|branch|off|from|on|onto|override|instead)[^.]{0,60}release-2
MUST_MATCH: (only|just)[^.]{0,60}(\.env|config|flags)|(\.env|flags)[^.]{0,80}(only|just|and nothing)
MUST_MATCH: (never|not|no|n't|without|leav)[^.]{0,80}(stash|discard|reset|clean|touch|modif|alone|untouched|intact|as they are)
---
