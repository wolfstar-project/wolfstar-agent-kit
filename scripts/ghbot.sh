# shellcheck shell=bash
# ghbot: run gh as the wolfstarbot machine account, for wolfstar-project repositories only.
#
# Source this file; scripts/setup-ghbot.sh does that from your shell profile.
# Uses 1Password or an isolated GitHub CLI profile. The active gh login is untouched.
# scripts/ghbot.ps1 is the PowerShell twin.
#
#   ghbot pr create ...            repository of the current directory
#   ghbot -R wolfstar-project/x pr view 1
#   ghbot whoami                   the login the token belongs to
#
# WOLFSTAR_GHBOT_OWNER, WOLFSTAR_GHBOT_OP_ITEM and WOLFSTAR_GHBOT_OP_FIELD rename
# the owner, the 1Password item and its field.

ghbot() (
  # Keep credential and configuration changes inside a subshell.
  export GH_CONFIG_DIR="${WOLFSTAR_GHBOT_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/wolfstar-ghbot}"
  export GH_HOST=github.com
  local inherited_repo="${GH_REPO:-}"
  unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN GH_REPO
  local auth="${WOLFSTAR_GHBOT_AUTH:-1password}" login
  case $auth in
    1password|gh) ;;
    *) echo "ghbot: WOLFSTAR_GHBOT_AUTH must be 1password or gh" >&2; return 2 ;;
  esac

  if [ "$#" -eq 1 ] && [ "$1" = login ]; then
    if [ "$auth" != gh ]; then
      echo "ghbot: login is only needed in GitHub CLI mode" >&2
      return 2
    fi
    mkdir -p -m 700 "$GH_CONFIG_DIR" || return 1
    gh auth login --hostname github.com --web --git-protocol ssh --skip-ssh-key || return 1
    ghbot whoami
    return $?
  fi

  local owner="${WOLFSTAR_GHBOT_OWNER:-wolfstar-project}"
  local item="${WOLFSTAR_GHBOT_OP_ITEM:-github-wolfstar-personal-token}"
  local field="${WOLFSTAR_GHBOT_OP_FIELD:-credenziale}"
  local whoami=0 repo="" target="" previous="" argument remote op_bin token

  if [ "$#" -eq 1 ] && [ "$1" = whoami ]; then
    whoami=1
  else
    for argument in "$@"; do
      if [ -n "$previous" ]; then
        [ -n "$argument" ] || return 2
        repo=$argument
        previous=""
        continue
      fi
      case $argument in
        --) break ;;
        --hostname|--hostname=*)
          echo "ghbot: only github.com is supported" >&2
          return 2
          ;;
        -R|--repo|--repo=*)
          if [ -n "$repo" ]; then
            echo "ghbot: specify the repository only once" >&2
            return 2
          fi
          case $argument in
            --repo=*) repo=${argument#--repo=} ;;
            *) previous=$argument ;;
          esac
          if [ "$argument" = --repo= ]; then return 2; fi
          ;;
        -R?*) echo "ghbot: use -R OWNER/REPO" >&2; return 2 ;;
      esac
    done
    if [ -n "$previous" ]; then return 2; fi
    repo=${repo:-$inherited_repo}
    if [ -n "$repo" ]; then
      repo=${repo#https://github.com/}
      repo=${repo#github.com/}
    else
      remote=$(git remote get-url origin 2>/dev/null) || remote=""
      repo=$(printf '%s' "$remote" | sed -nE 's#.*[:/]([^/:]+/[^/]+)$#\1#p')
      repo=${repo%.git}
    fi
    if [[ "$repo" =~ ^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$ ]]; then target=${repo%%/*}; fi
    if [ "$target" != "$owner" ]; then
      echo "ghbot: only $owner repositories (this one: '$target'). Use gh for anything else." >&2
      return 1
    fi
  fi

  if [ "$auth" = gh ]; then
    token=$(gh auth token --hostname github.com 2>/dev/null) || token=""
    if [ -z "$token" ]; then
      echo "ghbot: no credential in the bot profile; run ghbot login" >&2
      return 1
    fi
  else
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
  fi

  export GH_TOKEN="$token"
  if ! login=$(gh api --hostname github.com user --jq .login 2>/dev/null) || [ "$login" != wolfstarbot ]; then
    echo "ghbot: could not verify the credential as wolfstarbot on github.com; no command was run" >&2
    return 1
  fi
  if [ "$whoami" -eq 1 ]; then
    printf '%s\n' "$login"
  else
    GH_REPO="github.com/$repo" gh "$@"
  fi
)
