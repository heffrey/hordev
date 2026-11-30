#!/usr/bin/env bash
# Launcher checks require the same Python 3.11+ used by the launcher.
set -euo pipefail
exec "${HORDEV_PYTHON:-python3}" "$(dirname "$0")/codex-launcher.test.py"
