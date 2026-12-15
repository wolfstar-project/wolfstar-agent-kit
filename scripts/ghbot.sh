# shellcheck shell=bash
# ghbot: run gh as the wolfstarbot machine account, for wolfstar-project repositories only.
#
# Source this file; scripts/setup-ghbot.sh does that from your shell profile.
# Each call reads the token from 1Password and gives it to that one gh command as
# GH_TOKEN. Nothing is written to disk, and the active gh login is untouched.
# It refuses any owner other than wolfstar-project, and any repository it cannot
# name. Without -R it pins gh to the repository of origin (GH_REPO), so a second
# remote such as upstream cannot redirect the command. scripts/setup-ghbot.ps1 installs the PowerShell twin, scripts/ghbot.ps1.
#
#   ghbot pr create ...            repository of the current directory
#   ghbot -R wolfstar-project/x pr view 1
#   ghbot whoami                   the login the token belongs to
#
# WOLFSTAR_GHBOT_OWNER, WOLFSTAR_GHBOT_OP_ITEM and WOLFSTAR_GHBOT_OP_FIELD rename
# the owner, the 1Password item and its field.

ghbot() {
  local owner="${WOLFSTAR_GHBOT_OWNER:-wolfstar-project}"
  local item="${WOLFSTAR_GHBOT_OP_ITEM:-github-wolfstar-personal-token}"
  local field="${WOLFSTAR_GHBOT_OP_FIELD:-credenziale}"
  local whoami=0 repo="" target="" previous="" pinned="" argument remote op_bin token

  if [ "$#" -eq 1 ] && [ "$1" = whoami ]; then
    whoami=1
  else
    for argument in "$@"; do
      if [ "$previous" = -R ] || [ "$previous" = --repo ]; then
        repo=$argument
        break
      fi
      case $argument in
        --repo=*)
          repo=${argument#--repo=}
          break
          ;;
      esac
      previous=$argument
    done
    if [ -n "$repo" ]; then
      repo=${repo#https://}
      repo=${repo#http://}
      case $repo in
        */*/*) repo=${repo#*/} ;; # host/owner/name -> owner/name
      esac
      target=${repo%%/*}
    elif [ -n "${GH_REPO:-}" ]; then
      repo=${GH_REPO#https://}
      case $repo in
        */*/*) repo=${repo#*/} ;;
      esac
      target=${repo%%/*}
    else
      # Pin gh to origin: another remote (upstream) must not decide where the command goes.
      remote=$(git remote get-url origin 2>/dev/null) || remote=""
      pinned=$(printf '%s' "$remote" | sed -nE 's#.*[:/]([^/:]+/[^/]+)$#\1#p')
      pinned=${pinned%.git}
      target=${pinned%%/*}
    fi
    if [ "$target" != "$owner" ]; then
      echo "ghbot: only $owner repositories (this one: '$target'). Use gh for anything else." >&2
      return 1
    fi
  fi

  if command -v op >/dev/null 2>&1; then
    op_bin=op
  elif command -v op.exe >/dev/null 2>&1; then
    op_bin=op.exe # WSL: the 1Password CLI of the Windows host
  else
    echo "ghbot: the 1Password CLI (op) is not installed" >&2
    return 1
  fi
  token=$("$op_bin" item get "$item" --fields "label=$field" --reveal 2>/dev/null) || token=""
  token=${token%$'\r'}
  if [ -z "$token" ]; then
    echo "ghbot: could not read the token from 1Password (is it unlocked?)" >&2
    return 1
  fi

  (
    export GH_TOKEN=$token
    [ -n "$pinned" ] && export GH_REPO=$pinned
    if [ "$whoami" -eq 1 ]; then gh api user --jq .login; else gh "$@"; fi
  )
}
