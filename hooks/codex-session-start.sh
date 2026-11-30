#!/usr/bin/env bash
# Select Codex mechanics without changing the shared hook protocol.
set -euo pipefail
export HORDEV_RUNTIME=codex
exec bash "$(dirname "${BASH_SOURCE[0]}")/session-start.sh" "$@"
