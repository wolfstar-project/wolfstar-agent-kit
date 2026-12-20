#!/usr/bin/env bash
# PreToolUse (Bash): send GitHub writes on wolfstar-project repositories through ghbot.
# ghbot runs gh as wolfstarbot. Plain gh runs as the owner's personal account.
source "$(dirname "$0")/check-config.sh"
source "$(dirname "$0")/command-text.sh"
source "$(dirname "$0")/hit-log.sh"
is_hook_disabled "ghbot-routing" && exit 0

input=$(cat)
command=$(printf '%s' "$input" | jq -r '.tool_input.command // .tool_input.cmd // empty' 2>/dev/null)
[ -n "$command" ] || exit 0
code=$(command_code "$command" true)

owner="${WOLFSTAR_GHBOT_OWNER:-wolfstar-project}"
directory=$(printf '%s' "$input" | jq -r '.cwd // empty' 2>/dev/null)
[ -n "$directory" ] || directory=$PWD

reason="Use ghbot for GitHub writes on $owner repositories. ghbot runs gh as wolfstarbot. Example: WOLFSTAR_AGENT_PR_SKILL=1 ghbot pr create. If ghbot fails, stop and report it. Never fall back to your own gh login."

deny() {
  jq -nc --arg reason "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$reason}}'
  log_hook_hit deny "$reason" "$input"
  exit 0
}

# Prints the owner of a repository selector: owner/repo, a github.com URL, or a Git remote URL.
selector_owner() {
  local value=${1%.git}
  value=${value%/}
  printf '%s' "$value" | sed -nE 's#^(.*[:/])?([^/:[:space:]]+)/[^/:[:space:]]+$#\2#p'
}

# Prints the owner of the origin remote of a directory, or nothing outside a checkout.
remote_owner() {
  local remote
  remote=$(git -C "$1" remote get-url origin 2>/dev/null) || return 0
  selector_owner "$remote"
}

is_owner() {
  [ -n "$1" ] && [ "${1,,}" = "${owner,,}" ]
}

lead_item='[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|env([[:space:]]+(-u[[:space:]]+[A-Za-z_][A-Za-z0-9_]*|--unset=[^[:space:]]+|-i|--ignore-environment))*|timeout([[:space:]]+[^[:space:]]+)?|bash[[:space:]]+-c|sh[[:space:]]+-c|command|exec|do|then|else|!'
lead="((${lead_item})[[:space:]]+)*"
global_repo='((--repo|-R)[[:space:]]+[^[:space:]]+[[:space:]]+|--repo=[^[:space:]]+[[:space:]]+)*'
gh_call="^[[:space:]\(\`]*${lead}([^[:space:]]*/)?gh[[:space:]]+${global_repo}(api|pr|issue|label|release|run|workflow)[[:space:]]+([^[:space:]]+)"
change_directory='^[[:space:]\(]*cd[[:space:]]+([^[:space:]]+)[[:space:]]*$'

IFS=';|&' read -r -a calls <<< "$code"
for call in "${calls[@]}"; do
  # A cd earlier in the same command moves the checkout that gh reads.
  if [[ "$call" =~ $change_directory ]]; then
    target=${BASH_REMATCH[1]}
    target=${target/#\~/$HOME}
    [[ "$target" = /* ]] || target="$directory/$target"
    directory=$target
    continue
  fi
  [[ "$call" =~ $gh_call ]] || continue
  invocation=${BASH_REMATCH[0]}
  family=${BASH_REMATCH[9]}
  action=${BASH_REMATCH[10]}

  if [ "$family" = api ]; then
    # A field flag makes gh send POST unless the method is set.
    if [[ "$call" =~ [[:space:]](-X[[:space:]]*|--method[=[:space:]]+)([A-Za-z]+)([[:space:]]|$) ]]; then
      method=${BASH_REMATCH[2]^^}
    elif [[ "$call" =~ [[:space:]](-f|-F|--field|--raw-field|--input)([=[:space:]]|$) ]]; then
      method=POST
    else
      method=GET
    fi
    [ "$method" = GET ] || [ "$method" = HEAD ] && continue
    # The endpoint is the first word after api that is no option and no option value.
    path=''
    skip=false
    read -r -a words <<< "${call#*[[:space:]]api[[:space:]]}"
    for word in "${words[@]}"; do
      if [ "$skip" = true ]; then skip=false; continue; fi
      case "$word" in
        -X | --method | -H | --header | -f | -F | --field | --raw-field | --input | -q | --jq | -t | --template | \
          -p | --preview | --hostname | --cache) skip=true ;;
        -*) ;;
        *) path=$word; break ;;
      esac
    done
    path=${path#/}
    case "$path" in
      'repos/{owner}/'* | 'repos/:owner/'*) ;;
      repos/*/*) is_owner "$(printf '%s' "$path" | cut -d/ -f2)" && deny; continue ;;
      orgs/*) is_owner "$(printf '%s' "$path" | cut -d/ -f2)" && deny; continue ;;
      *) continue ;;
    esac
  else
    case "$family $action" in
      'pr create' | 'pr edit' | 'pr comment' | 'pr review' | 'pr merge' | 'pr close' | 'pr reopen' | \
        'pr ready' | 'pr lock' | 'pr unlock' | 'pr update-branch' | \
        'issue create' | 'issue edit' | 'issue comment' | 'issue close' | 'issue reopen' | 'issue delete' | \
        'issue transfer' | 'issue pin' | 'issue unpin' | 'issue lock' | 'issue unlock' | 'issue develop' | \
        'label create' | 'label edit' | 'label delete' | 'label clone' | \
        'release create' | 'release edit' | 'release delete' | 'release upload' | 'release delete-asset' | \
        'run rerun' | 'run cancel' | 'run delete' | \
        'workflow run' | 'workflow enable' | 'workflow disable') ;;
      *) continue ;;
    esac
  fi

  # An explicit selector names the repository. Without one, gh reads GH_REPO, then origin.
  selected=''
  read -r -a words <<< "$call"
  for ((index = 0; index < ${#words[@]}; index++)); do
    case "${words[$index]}" in
      --repo | -R) selected=${words[$((index + 1))]:-} ;;
      --repo=*) selected=${words[$index]#--repo=} ;;
    esac
  done
  if [ -z "$selected" ] && [[ "$invocation" =~ (^|[[:space:]])GH_REPO=([^[:space:]]+) ]]; then
    selected=${BASH_REMATCH[2]}
  fi
  if [ -n "$selected" ]; then
    is_owner "$(selector_owner "$selected")" && deny
  else
    is_owner "$(remote_owner "$directory")" && deny
  fi
done
exit 0
