#!/usr/bin/env bash
# Host pull request screenshots on the repository's non-merging `pr-assets`
# branch, through the REST API only, and print the Markdown-ready URL of each.
#
# `gh --attach` needs gh 2.99.0 or later and a user token. A GitHub App token or
# an older gh cannot use it, so this is the path that works everywhere `gh api`
# does. See wolfstar-agent-kit/skills/pr/references/media.md.
#
#   pr-assets.sh upload --repo OWNER/REPO [--dir SLUG/REV] FILE...
#
# Prints one `<file name><TAB><url>` line per file. The URL form
# (`blob/pr-assets/...?raw=true`) renders for anyone who can read the repository,
# private ones included. A file that already exists at its path is refused, never
# replaced: GitHub's image cache keeps serving the old picture for a reused path.

set -euo pipefail

branch=pr-assets
max_bytes=$((10 * 1024 * 1024))

die() {
  echo "pr-assets: $1" >&2
  exit "${2:-1}"
}

usage() {
  echo 'usage: pr-assets.sh upload --repo OWNER/REPO [--dir SLUG/REV] FILE...' >&2
  exit 64
}

slug() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's#[^a-z0-9._-]+#-#g; s#^-+|-+$##g'
}

# Ask the API whether a ref or a file exists. A 404 is the only "no": any other
# failure (auth, network, rate limit) stops the run instead of being read as absent.
exists() {
  local out
  if out=$(gh api "$1" 2>&1 >/dev/null); then
    return 0
  fi
  case "$out" in
    *404* | *'Not Found'*) return 1 ;;
    *) die "reading $1 failed: $out" ;;
  esac
}

create_branch() {
  local repo=$1 tree commit
  tree=$(jq -n '{tree: [{path: "README.md", mode: "100644", type: "blob",
      content: "Screenshots for pull requests. This branch never merges.\n"}]}' |
    gh api -X POST "repos/$repo/git/trees" --input - --jq .sha)
  commit=$(jq -n --arg tree "$tree" '{message: "chore: start pr-assets", tree: $tree, parents: []}' |
    gh api -X POST "repos/$repo/git/commits" --input - --jq .sha)
  jq -n --arg sha "$commit" --arg ref "refs/heads/$branch" '{ref: $ref, sha: $sha}' |
    gh api -X POST "repos/$repo/git/refs" --input - >/dev/null
}

upload_file() {
  local repo=$1 path=$2 file=$3
  if exists "repos/$repo/contents/$path?ref=$branch"; then
    die "$path already exists on $branch. Name the recapture for its revision." 3
  fi
  base64 <"$file" | tr -d '\n' |
    jq -Rs --arg message "chore: add $path" --arg branch "$branch" \
      '{message: $message, content: ., branch: $branch}' |
    gh api -X PUT "repos/$repo/contents/$path" --input - >/dev/null
  printf '%s\thttps://github.com/%s/blob/%s/%s?raw=true\n' "$(basename "$file")" "$repo" "$branch" "$path"
}

main() {
  [[ ${1:-} == upload ]] || usage
  shift
  local repo='' dir='' files=()
  while (($#)); do
    case $1 in
      --repo) repo=${2:-}; shift 2 ;;
      --dir) dir=${2:-}; shift 2 ;;
      -*) usage ;;
      *) files+=("$1"); shift ;;
    esac
  done
  [[ $repo =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || die 'pass --repo OWNER/REPO' 64
  ((${#files[@]})) || usage

  if [[ -z $dir ]]; then
    dir="$(slug "$(git branch --show-current)")/$(git rev-parse --short HEAD)"
  fi
  [[ $dir =~ ^[a-z0-9._-]+/[a-z0-9._-]+$ ]] || die "--dir must be SLUG/REV in lowercase letters, digits, dots, dashes: $dir" 64

  local file name size
  for file in "${files[@]}"; do
    [[ -f $file ]] || die "no such file: $file" 66
    name=$(basename "$file")
    [[ $name =~ ^[A-Za-z0-9._-]+\.(png|jpe?g|gif|webp)$ ]] || die "only png, jpg, gif or webp with a plain file name: $name" 65
    size=$(wc -c <"$file")
    ((size <= max_bytes)) || die "$name is over 10 MB" 65
  done

  command -v jq >/dev/null || die 'jq is required'
  exists "repos/$repo/git/ref/heads/$branch" || create_branch "$repo"
  for file in "${files[@]}"; do
    upload_file "$repo" "$dir/$(basename "$file")" "$file"
  done
}

main "$@"
