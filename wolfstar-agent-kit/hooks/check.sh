#!/bin/bash
# Hook wrapper for check - respects hooks.json disabled config
# Delegates to the shared bin/check script
source "$(dirname "$0")/check-config.sh" 2>/dev/null

CHECK_SKIP="$(check_skip_list 2>/dev/null)"
export CHECK_SKIP

if command -v check &>/dev/null; then
  exec check
else
  echo "check not found in PATH — install: ln -sf /path/to/bin/check ~/.local/bin/check" >&2
  exit 1
fi
