#!/usr/bin/env bash

set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
assets_script="$script_dir/pr-assets.sh"
test_root=$(mktemp -d)
trap 'rm -rf "$test_root"' EXIT

state="$test_root/state"
mkdir -p "$state/files" "$test_root/bin"

# A stand-in for `gh api` that keeps the repository's pr-assets branch in a
# directory, answers 404 for what is not there, and records every call.
cat >"$test_root/bin/gh" <<'FAKE'
#!/usr/bin/env bash
set -euo pipefail
state=$FAKE_GH_STATE
[[ $1 == api ]] || { echo "unexpected gh $*" >&2; exit 2; }
shift
method=GET
endpoint=''
input=''
while (($#)); do
  case $1 in
    -X) method=$2; shift 2 ;;
    --input) input=$2; shift 2 ;;
    --jq) shift 2 ;;
    *) endpoint=$1; shift ;;
  esac
done
echo "$method $endpoint" >>"$state/calls"
[[ -z ${FAKE_GH_FAIL:-} ]] || { echo "gh: $FAKE_GH_FAIL" >&2; exit 1; }
body=''
[[ $input != - ]] || body=$(cat)
case "$method $endpoint" in
  "GET repos/o/r/git/ref/heads/pr-assets")
    [[ -e $state/branch ]] || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; } ;;
  "POST repos/o/r/git/trees") echo tree1 ;;
  "POST repos/o/r/git/commits")
    jq -e '.parents == [] and .tree == "tree1"' <<<"$body" >/dev/null || exit 3
    echo commit1 ;;
  "POST repos/o/r/git/refs")
    jq -e '.ref == "refs/heads/pr-assets" and .sha == "commit1"' <<<"$body" >/dev/null || exit 3
    touch "$state/branch" ;;
  "GET repos/o/r/contents/"*"?ref=pr-assets")
    path=${endpoint#repos/o/r/contents/}
    path=${path%%\?*}
    [[ -e $state/files/${path//\//__} ]] || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; } ;;
  "PUT repos/o/r/contents/"*)
    path=${endpoint#repos/o/r/contents/}
    jq -e '.branch == "pr-assets"' <<<"$body" >/dev/null || exit 3
    jq -r .content <<<"$body" | base64 -d >"$state/files/${path//\//__}" ;;
  *) echo "unexpected call: $method $endpoint" >&2; exit 2 ;;
esac
FAKE
chmod +x "$test_root/bin/gh"

export PATH="$test_root/bin:$PATH"
export FAKE_GH_STATE="$state"

printf 'before-bytes' >"$test_root/before.png"
printf 'after-bytes' >"$test_root/after.png"

# First upload: starts the branch, uploads both files, prints a raw=true URL each.
out=$(bash "$assets_script" upload --repo o/r --dir my-branch/abc1234 "$test_root/before.png" "$test_root/after.png")
printf '%s\n' "$out" | head -n1 | grep -qxF $'before.png\thttps://github.com/o/r/blob/pr-assets/my-branch/abc1234/before.png?raw=true'
printf '%s\n' "$out" | tail -n1 | grep -qxF $'after.png\thttps://github.com/o/r/blob/pr-assets/my-branch/abc1234/after.png?raw=true'
[[ $(cat "$state/files/my-branch__abc1234__before.png") == before-bytes ]]
grep -qx 'POST repos/o/r/git/refs' "$state/calls"

# The branch exists now: a second capture must not recreate it.
: >"$state/calls"
printf 'recapture' >"$test_root/after-def5678.png"
bash "$assets_script" upload --repo o/r --dir my-branch/def5678 "$test_root/after-def5678.png" >/dev/null
if grep -q 'git/trees\|git/refs' "$state/calls"; then
  echo 'recreated an existing pr-assets branch' >&2
  exit 1
fi

# A reused path is refused, and the stored file is untouched.
set +e
message=$(bash "$assets_script" upload --repo o/r --dir my-branch/abc1234 "$test_root/before.png" 2>&1 >/dev/null)
status=$?
set -e
if [[ $status -ne 3 ]]; then
  echo "expected exit 3 for a reused path, received $status" >&2
  exit 1
fi
# The exit code is not part of the message.
if [[ $message =~ [0-9]$ ]]; then
  echo "the error message ends with the exit code: $message" >&2
  exit 1
fi

# An API failure that is not a 404 stops the run instead of reading as "absent".
rm -f "$state/branch"
: >"$state/calls"
set +e
FAKE_GH_FAIL='HTTP 401: Bad credentials' bash "$assets_script" upload --repo o/r --dir x/y "$test_root/before.png" >/dev/null 2>&1
status=$?
set -e
if [[ $status -eq 0 ]] || [[ -e $state/branch ]]; then
  echo 'a 401 was treated as a missing branch' >&2
  exit 1
fi
# The fake logs a call before it fails it, so an attempted write would show here.
if grep -qE '^(POST|PUT) ' "$state/calls"; then
  echo 'a write was attempted after a failed read' >&2
  exit 1
fi

# Input that is not a screenshot never reaches the API.
: >"$state/calls"
printf 'x' >"$test_root/notes.txt"
for args in "--repo o/r $test_root/notes.txt" "--repo not-a-repo $test_root/before.png" "--repo o/r --dir Bad/Dir $test_root/before.png"; do
  # shellcheck disable=SC2086
  if bash "$assets_script" upload $args >/dev/null 2>&1; then
    echo "accepted: $args" >&2
    exit 1
  fi
done
[[ ! -s $state/calls ]] || { echo 'a rejected call reached the API' >&2; exit 1; }

echo 'pr-assets tests passed'
