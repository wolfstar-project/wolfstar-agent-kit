#!/usr/bin/env bash
# Installs ghbot (scripts/ghbot.sh) for bash and WSL: copies it to
# ~/.local/share/wolfstar-agent-kit and sources it from a marked block in the
# profile. Running it again replaces the block, so it is safe to repeat.
#
#   scripts/setup-ghbot.sh [--profile FILE] [--auth gh|1password] [--uninstall]
#
# The profile defaults to ~/.bashrc. WOLFSTAR_GHBOT_HOME moves the install directory.
set -euo pipefail

begin='# >>> wolfstar-agent-kit ghbot >>>'
end='# <<< wolfstar-agent-kit ghbot <<<'
source_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
dest_dir=${WOLFSTAR_GHBOT_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/wolfstar-agent-kit}
profile=$HOME/.bashrc
uninstall=0
auth=""

while [ "$#" -gt 0 ]; do
  case $1 in
    --profile)
      [ "$#" -ge 2 ] || { echo "setup-ghbot: --profile needs a file" >&2; exit 2; }
      profile=$2
      shift 2
      ;;
    --auth)
      [ "$#" -ge 2 ] || { echo "setup-ghbot: --auth needs gh or 1password" >&2; exit 2; }
      case $2 in gh|1password) auth=$2 ;; *) echo "setup-ghbot: --auth must be gh or 1password" >&2; exit 2 ;; esac
      shift 2
      ;;
    --uninstall)
      uninstall=1
      shift
      ;;
    -h | --help)
      sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "setup-ghbot: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

# Prints the profile without the marked block.
strip_block() {
  [ -f "$profile" ] || return 0
  awk -v begin="$begin" -v end="$end" '
    $0 == begin { skipping = 1; next }
    $0 == end { skipping = 0; next }
    !skipping { print }
  ' "$profile"
}

write_profile() {
  local content=$1 temporary
  temporary=$(mktemp "${profile}.XXXXXX")
  printf '%s' "$content" >"$temporary"
  mv "$temporary" "$profile"
}

if [ "$uninstall" -eq 1 ]; then
  if [ -f "$profile" ]; then
    write_profile "$(strip_block)
"
  fi
  rm -f "$dest_dir/ghbot.sh"
  echo "ghbot removed from $profile"
  exit 0
fi

if [ -z "$auth" ]; then
  auth=1password
  if [ -f "$profile" ]; then
    saved_auth=$(awk -v begin="$begin" -v end="$end" '
      $0 == begin { managed = 1; next }
      $0 == end { managed = 0 }
      managed && /^export WOLFSTAR_GHBOT_AUTH=(gh|1password)$/ { sub(/.*=/, ""); print; exit }
    ' "$profile")
    auth=${saved_auth:-$auth}
  fi
  if [ -t 0 ] && [ -t 1 ]; then
    read -r -p "GitHub login: gh (without 1Password) or 1password [$auth]: " choice
    auth=${choice:-$auth}
    case $auth in gh|1password) ;; *) echo "setup-ghbot: choose gh or 1password" >&2; exit 2 ;; esac
  fi
fi

mkdir -p "$dest_dir" "$(dirname "$profile")"
cp "$source_dir/ghbot.sh" "$dest_dir/ghbot.sh"
if [ -f "$profile" ] && [ ! -e "$profile.bak-before-ghbot" ]; then
  cp "$profile" "$profile.bak-before-ghbot"
fi
current=$(strip_block)
write_profile "${current:+$current
}
$begin
export WOLFSTAR_GHBOT_AUTH=$auth
[ -f \"$dest_dir/ghbot.sh\" ] && . \"$dest_dir/ghbot.sh\"
$end
"
if [ "$auth" = gh ]; then
  echo "ghbot installed in $profile (open a new shell, run ghbot login as wolfstarbot, then ghbot whoami)"
else
  echo "ghbot installed in $profile (open a new shell, then run: ghbot whoami)"
fi
