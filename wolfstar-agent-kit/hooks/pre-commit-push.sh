#!/bin/bash
# PreToolUse (Bash): run `check` before a commit, push, or pull request, and deny on failure.
# Tests are skipped: a full suite can outlast the hook timeout, and a timeout allows the call. CI runs them.

source "$(dirname "$0")/check-config.sh"
source "$(dirname "$0")/command-text.sh"
source "$(dirname "$0")/hit-log.sh"

input=$(cat)
command=$(printf '%s' "$input" | jq -r '.tool_input.command // .tool_input.cmd // empty')
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
[ -n "$command" ] || exit 0

lead='((([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*)|env|command|timeout[[:space:]]+[^[:space:]]+)[[:space:]]+)*'
gated="^[[:space:]]*${lead}(git([[:space:]]+-C[[:space:]]+([^[:space:]]+))?[[:space:]]+(commit|push)|gh(bot)?[[:space:]]+pr[[:space:]]+create)([[:space:]]|$)"
change_directory='^[[:space:]]*cd[[:space:]]+([^[:space:]]+)[[:space:]]*$'

# Prints $2 as seen from directory $1.
resolve() {
  local path="${2/#\~/$HOME}"
  [[ "$path" = /* ]] && printf '%s' "$path" || printf '%s/%s' "$1" "$path"
}

# Walk the command in order, so a `cd` before the call moves the checked directory.
target="${cwd:-$PWD}"
verb=""
IFS=';|&()' read -r -a segments <<<"$(command_code "$command" true)"
for segment in "${segments[@]}"; do
  if [[ "$segment" =~ $change_directory ]]; then
    target=$(resolve "$target" "${BASH_REMATCH[1]}")
  elif [[ "$segment" =~ $gated ]]; then
    [ -n "${BASH_REMATCH[6]}" ] && target=$(resolve "$target" "${BASH_REMATCH[6]}")
    verb="${BASH_REMATCH[7]:-pr}"
    break
  fi
done
[ -n "$verb" ] || exit 0

# A directory that does not exist fails in the shell, so there is nothing to check.
root=$(git -C "$target" rev-parse --show-toplevel 2>/dev/null) || root="$target"
cd "$root" 2>/dev/null || exit 0
is_hook_disabled "pre-commit-push" && exit 0

context=""
[ "$verb" = commit ] && context='Commit format: type(scope): description. Types: feat/fix/docs/refactor/test/chore. Scope: monorepo folder or treeshakable export name, omit if neither applies. Subject under 70 chars.'

if ! command -v check >/dev/null 2>&1; then
  context="${context:+$context }\`check\` is not on PATH, so nothing ran. Install: ln -sf <wolfstar-agent-kit>/bin/check ~/.local/bin/check"
elif ! output=$(CHECK_SKIP="$(check_skip_list)test," check </dev/null 2>&1); then
  reason="\`check\` failed in $root. Fix every failure, then retry."$'\n'"$(printf '%s' "$output" | tail -c 4000)"
  jq -nc --arg reason "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$reason}}'
  log_hook_hit deny "$reason" "$input"
  exit 0
fi

[ -n "$context" ] && jq -nc --arg context "$context" '{hookSpecificOutput:{hookEventName:"PreToolUse",additionalContext:$context}}'
exit 0
