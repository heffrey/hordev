# Hordev contributor instructions

Read [CLAUDE.md](CLAUDE.md) for the repository's architecture, public-repository
rules, test command, version synchronization and release process. Those repository
rules apply to both agents; its Claude model aliases and tool examples are
implemented by [adapters/claude.md](adapters/claude.md), not Codex APIs.

For Codex mechanics read [adapters/codex.md](adapters/codex.md). Keep workflow
instructions shared under `skills/`; put runtime-specific behavior in adapters
and hook wrappers. Run `bash tests/run.sh` after hook/script changes and run the
portability check after editing shared instructions. Respect explicit user
instructions and runtime permission boundaries.
