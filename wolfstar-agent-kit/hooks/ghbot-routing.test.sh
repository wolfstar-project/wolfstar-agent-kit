#!/usr/bin/env bash
# Verifies GitHub writes on wolfstar-project repositories go through ghbot.
set -uo pipefail

# Hook decisions append to the hit log. Keep test runs out of the real one.
export XDG_STATE_HOME="$(mktemp -d)"
root="$(mktemp -d)"
trap 'rm -rf "$XDG_STATE_HOME" "$root"' EXIT
unset WOLFSTAR_GHBOT_OWNER

hook="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/ghbot-routing.sh"
fail=0

checkout() {
  git init -q "$root/$1"
  git -C "$root/$1" remote add origin "$2"
}
checkout org 'git@github-wolfstarbot:wolfstar-project/wolfstar.rocks.git'
checkout org-https 'https://github.com/wolfstar-project/wolfstar-agent-kit'
checkout other 'git@github.com:someone/else.git'
mkdir -p "$root/plain"

decision() {
  local out
  out="$(jq -nc --arg command "$2" --arg cwd "$root/$1" '{cwd:$cwd,tool_input:{command:$command}}' | bash "$hook")"
  [ -n "$out" ] || { echo allow; return; }
  printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision'
}

expect() {
  local want="$1" where="$2" command="$3" got
  got="$(decision "$where" "$command")"
  if [ "$got" != "$want" ]; then
    printf 'FAIL  expected %s, got %s in %s for: %s\n' "$want" "$got" "$where" "$command"
    fail=1
  fi
}

# The origin remote of the checkout selects the repository.
expect deny org 'WOLFSTAR_AGENT_PR_SKILL=1 gh pr create --fill'
expect deny org-https 'gh pr comment 3 --body hi'
expect deny org 'gh pr merge 3 --squash'
expect deny org 'gh issue create --title t --body b'
expect deny org 'gh release create v1.0.0'
expect deny org 'gh label create bug'
expect deny org 'gh run rerun 123'
expect deny org 'git status && gh pr review 3 --approve'
expect allow other 'gh pr create --fill'
expect allow plain 'gh pr create --fill'

# ghbot is the allowed route, with or without a path.
expect allow org 'WOLFSTAR_AGENT_PR_SKILL=1 ghbot pr create --fill'
expect allow org 'ghbot pr comment 3 --body hi'
expect allow org '~/.local/bin/ghbot pr merge 3'

# Reads stay with github-read-routing.
expect allow org 'gh pr view 3'
expect allow org 'gh pr list'
expect allow org 'gh pr checks 3'
expect allow org 'gh run watch 123'
expect allow org 'gh api repos/wolfstar-project/wolfstar.rocks/pulls'

# An explicit selector wins over the checkout.
expect deny other 'gh pr comment 3 -R wolfstar-project/wolfstar.rocks --body hi'
expect deny other 'gh -R wolfstar-project/wolfstar.rocks pr close 3'
expect deny plain 'gh issue comment 1 --repo=https://github.com/wolfstar-project/wolfstar --body hi'
expect deny plain 'GH_REPO=wolfstar-project/wolfstar gh issue close 1'
expect deny plain 'gh pr edit 3 --repo "Wolfstar-Project/wolfstar.rocks" --add-label ready'
expect allow org 'gh pr comment 3 -R someone/else --body hi'

# A cd earlier in the command moves the checkout.
expect deny plain "cd $root/org && gh pr create --fill"
expect deny plain "$(printf 'cd %s\ngh pr create --fill' "$root/org")"
expect allow org "cd $root/other && gh pr create --fill"

# API writes name the repository in the path, or read it from the checkout.
expect deny plain 'gh api repos/wolfstar-project/wolfstar.rocks/issues/3/comments -f body=hi'
expect deny plain 'gh api /repos/wolfstar-project/wolfstar.rocks/pulls/3 -X PATCH -f state=closed'
expect deny plain 'gh api --method DELETE repos/wolfstar-project/x/labels/bug'
expect deny plain 'gh api orgs/wolfstar-project/teams -F name=x'
expect deny org 'gh api repos/{owner}/{repo}/issues/3/comments -f body=hi'
expect allow other 'gh api repos/{owner}/{repo}/issues/3/comments -f body=hi'
expect allow plain 'gh api repos/wolfstar-project/x/pulls -X GET -f state=open'
expect allow plain 'gh api repos/someone/else/issues -f title=x'
expect allow org 'gh api user -X PATCH -f bio=x'

# Prose is not a call.
expect allow org 'echo gh pr create'
expect allow org "$(printf 'cat > /tmp/note.md <<EOF\ngh pr merge 3\nEOF')"

# The deny names ghbot and is logged once.
reason="$(jq -nc --arg cwd "$root/org" '{cwd:$cwd,tool_input:{command:"gh pr create --fill"}}' | bash "$hook" | jq -r '.hookSpecificOutput.permissionDecisionReason')"
case "$reason" in
  *'ghbot'*wolfstarbot*) ;;
  *) printf 'FAIL  unexpected reason: %s\n' "$reason"; fail=1 ;;
esac
if ! grep -q '"hook":"ghbot-routing.sh"' "$XDG_STATE_HOME/wolfstar-agent-kit/hook-hits.jsonl" 2>/dev/null; then
  echo 'FAIL  the deny wrote no hit log line'
  fail=1
fi

# WOLFSTAR_GHBOT_OWNER renames the organization, as it does for ghbot.
got="$(jq -nc --arg cwd "$root/other" '{cwd:$cwd,tool_input:{command:"gh pr create --fill"}}' \
  | WOLFSTAR_GHBOT_OWNER=someone bash "$hook" | jq -r '.hookSpecificOutput.permissionDecision // "allow"')"
[ "$got" = deny ] || { echo "FAIL  WOLFSTAR_GHBOT_OWNER was ignored: $got"; fail=1; }

# A project can turn the hook off.
mkdir -p "$root/org/.claude"
printf '{"disabled":["ghbot-routing"]}' > "$root/org/.claude/hooks.json"
got="$(cd "$root/org" && jq -nc '{tool_input:{command:"gh pr create --fill"}}' | bash "$hook")"
[ -z "$got" ] || { echo "FAIL  the disabled hook answered: $got"; fail=1; }

[ "$fail" -eq 0 ] && echo 'ghbot-routing hook tests passed'
exit "$fail"
