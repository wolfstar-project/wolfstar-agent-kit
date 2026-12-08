#!/usr/bin/env bash
# Removes clean, integrated Git worktrees older than a number of days, and the
# integrated local branches that no worktree has checked out.
#
# Usage: worktree-sweep.sh [--apply] [--days DAYS] [ROOT]
#
# A branch goes only when no worktree has it checked out, it is not the default
# branch, it is old enough, and the same proof as for a worktree shows it
# integrated. The ref is deleted against the exact commit that was checked, so a
# branch that moved in between stays. Without --apply the script only reports:
# `ready` names a worktree it would remove, and `branch-ready` a branch.
# worktree-sweep.ps1 is the Windows twin and applies the same rules.

set -uo pipefail

apply=false
stale_days=1
scan_root=$HOME

usage() {
  printf '%s\n' 'Usage: worktree-sweep.sh [--apply] [--days DAYS] [ROOT]' >&2
}

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

while (($#)); do
  case "$1" in
    --apply)
      apply=true
      ;;
    --days)
      shift
      [[ ${1:-} =~ ^[0-9]+$ ]] || { usage; exit 2; }
      stale_days=$1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      usage
      exit 2
      ;;
    *)
      scan_root=$1
      ;;
  esac
  shift
done

[[ -d $scan_root ]] || fail "The scan root does not exist: $scan_root"

worktrunk_bin=${WORKTREE_SWEEP_WT:-$(command -v wt 2>/dev/null || true)}
jq_bin=${WORKTREE_SWEEP_JQ:-$(command -v jq 2>/dev/null || true)}
realpath_bin=$(command -v realpath 2>/dev/null || true)
readlink_bin=$(command -v readlink 2>/dev/null || true)
gh_bin=$(command -v gh 2>/dev/null || true)
[[ -x $worktrunk_bin ]] || fail 'Worktrunk is not installed.'
[[ -x $jq_bin ]] || fail 'jq is not installed.'
[[ -x $realpath_bin ]] || fail 'realpath is not installed.'
[[ -x $readlink_bin ]] || fail 'readlink is not installed.'

now=$(date +%s)
repo_count=0
worktree_count=0
old_count=0
ready_count=0
removed_count=0
kept_count=0
branch_ready_count=0
branch_removed_count=0
error_count=0
declare -A seen_repositories=()
declare -A target_patch_ids=()

# Fetches must not wait for an interactive credential prompt in the daily service.
fetch_origin() {
  GIT_TERMINAL_PROMPT=0 timeout --signal=TERM --kill-after=5s 60s \
    git -C "$1" -c credential.interactive=never fetch --quiet --no-write-fetch-head origin "${@:2}"
}

github_repository_for() {
  local url
  url=$(git -C "$1" remote get-url origin 2>/dev/null) || return 1
  if [[ $url =~ ^(https://github.com/|git@github.com:|ssh://git@github.com/)([^/]+/[^/]+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]%.git}"
  else
    return 1
  fi
}

# Git cannot recognise an old squash merge after later edits touch the same files.
# A merged pull request supplies the missing link between source and destination.
is_github_integrated() {
  local repository=$1 head=$2 branch=$3 slug=$4 response entries canonical number pr_head merge base destination
  [[ -n $slug ]] || return 1
  if [[ ! -x $gh_bin ]]; then
    record_error "$repository" github-unavailable
    return 1
  fi
  if ! response=$(timeout --signal=TERM --kill-after=5s 60s "$gh_bin" api --hostname github.com graphql \
    -F owner="${slug%/*}" -F name="${slug#*/}" -F branch="$branch" \
    -f query='query($owner:String!,$name:String!,$branch:String!) {
      repository(owner:$owner,name:$name) {
        nameWithOwner
        pullRequests(headRefName:$branch,first:100,orderBy:{field:UPDATED_AT,direction:DESC}) {
          pageInfo { hasNextPage }
          nodes { number state headRefOid headRepository { nameWithOwner }
            baseRepository { nameWithOwner } baseRefName mergeCommit { oid } }
        }
      }
    }'); then
    record_error "$repository" github-query-failed
    return 1
  fi
  # Incomplete history must never hide an open pull request using this branch.
  if ! "$jq_bin" -e '.errors == null and
    .data.repository.pullRequests.pageInfo.hasNextPage == false and
    (.data.repository.pullRequests.nodes | type == "array")' <<< "$response" >/dev/null; then
    record_error "$repository" github-history-incomplete
    return 1
  fi
  if "$jq_bin" -e '.data.repository.pullRequests.nodes[] |
    select(.state == "OPEN")' <<< "$response" >/dev/null; then
    return 1
  fi
  # The origin URL can carry an old or differently cased name. GitHub still
  # resolves it, and the canonical name in the response decides the match.
  canonical=$("$jq_bin" -r '.data.repository.nameWithOwner' <<< "$response") || return 1
  entries=$("$jq_bin" -r --arg slug "$canonical" '.data.repository.pullRequests.nodes[] |
    select(.state == "MERGED" and (.baseRepository.nameWithOwner | ascii_downcase) == ($slug | ascii_downcase) and .mergeCommit.oid != null) |
    [.number, .headRefOid, .mergeCommit.oid, .baseRefName] | @tsv' <<< "$response") || return 1
  while IFS=$'\t' read -r number pr_head merge base; do
    [[ $number =~ ^[0-9]+$ && $pr_head =~ ^[0-9a-f]{40}$ && $merge =~ ^[0-9a-f]{40}$ ]] || continue
    git check-ref-format "refs/heads/$base" >/dev/null 2>&1 || continue
    [[ $branch != "$base" ]] || continue
    if ! git -C "$repository" cat-file -e "$pr_head^{commit}" 2>/dev/null; then
      fetch_origin "$repository" "refs/pull/$number/head" || continue
    fi
    git -C "$repository" merge-base --is-ancestor "$head" "$pr_head" 2>/dev/null || continue
    # All origin heads were fetched and pruned before inspection. Never fall back
    # to a local branch when the pull request's destination has been deleted.
    destination="refs/remotes/origin/$base"
    git -C "$repository" merge-base --is-ancestor "$merge" "$destination" 2>/dev/null || continue
    return 0
  done <<< "$entries"
  return 1
}

created_time_for() {
  local path=$1 created
  created=$(stat -c %W -- "$path/.git" 2>/dev/null || printf '0\n')
  ((created > 0)) || created=$(stat -c %Y -- "$path/.git" 2>/dev/null || printf '0\n')
  printf '%s\n' "$created"
}

default_target_for() {
  local repository=$1 remote_head primary_branch
  remote_head=$(git -C "$repository" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || true)
  if [[ -n $remote_head ]] && git -C "$repository" show-ref --verify --quiet "$remote_head"; then
    printf '%s\n' "$remote_head"
    return 0
  fi
  if git -C "$repository" show-ref --verify --quiet refs/remotes/origin/main; then
    printf '%s\n' refs/remotes/origin/main
    return 0
  fi
  if git -C "$repository" show-ref --verify --quiet refs/heads/main; then
    printf '%s\n' refs/heads/main
    return 0
  fi
  primary_branch=$(git -C "$repository" symbolic-ref --quiet HEAD 2>/dev/null || true)
  [[ -n $primary_branch ]] || return 1
  git -C "$repository" show-ref --verify --quiet "$primary_branch" || return 1
  printf '%s\n' "$primary_branch"
}

is_integrated() {
  local repository=$1 head=$2 target=$3 head_tree target_tree merged_tree patch_id cache_key
  if git -C "$repository" merge-base --is-ancestor "$head" "$target" 2>/dev/null; then
    return 0
  fi
  if git -C "$repository" diff --quiet "$target...$head" -- 2>/dev/null; then
    return 0
  fi
  head_tree=$(git -C "$repository" rev-parse "$head^{tree}" 2>/dev/null) || return 1
  target_tree=$(git -C "$repository" rev-parse "$target^{tree}" 2>/dev/null) || return 1
  if [[ $head_tree == "$target_tree" ]]; then
    return 0
  fi
  if merged_tree=$(git -C "$repository" merge-tree --write-tree "$target" "$head" 2>/dev/null) &&
    [[ $merged_tree == "$target_tree" ]]; then
    return 0
  fi
  # Later edits can make an already integrated squash merge conflict.
  # Match the complete branch patch against recent destination commits.
  patch_id=$(git -C "$repository" diff "$target...$head" -- |
    git patch-id --stable | awk '{print $1}') || return 1
  [[ -n $patch_id ]] || return 1
  cache_key="$repository:$target_tree"
  if [[ -z ${target_patch_ids[$cache_key]+present} ]]; then
    target_patch_ids[$cache_key]=$(git -C "$repository" log --max-count=256 --no-merges --format=medium -p "$target" -- |
      git patch-id --stable | awk '{print $1}') || return 1
  fi
  [[ $'\n'${target_patch_ids[$cache_key]}$'\n' == *$'\n'"$patch_id"$'\n'* ]]
}

has_live_claim() {
  local path=$1 common_git_dir claim
  common_git_dir=$(git -C "$path" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  for claim in "$common_git_dir"/wolfstar-agent-kit/worktree-claims/*.json; do
    [[ -f $claim ]] || continue
    if "$jq_bin" -e --arg path "$("$realpath_bin" "$path")" --argjson now "$now" \
      '.worktree == $path and (.durable == true or (.expires_epoch // 0) > $now)' "$claim" >/dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

has_live_process() {
  local path=$1 link cwd
  for link in /proc/[0-9]*/cwd; do
    # Some readlink implementations stop a bulk scan at one inaccessible link.
    # Processes can exit during this scan. Ignore vanished or inaccessible entries.
    cwd=$("$readlink_bin" "$link" 2>/dev/null) || continue
    [[ $cwd == "$path" || $cwd == "$path/"* ]] && return 0
  done
  return 1
}

keep() {
  local path=$1 reason=$2
  printf 'kept\t%s\treason=%s\n' "$path" "$reason"
  ((kept_count += 1))
}

record_error() {
  local path=$1 reason=$2
  printf 'error\t%s\treason=%s\n' "$path" "$reason" >&2
  ((error_count += 1))
}

# Lists every branch a worktree has checked out, the primary checkout and prunable
# entries included, because git refuses to delete a branch that any entry names.
checked_out_branches_for() {
  local field
  while IFS= read -r -d '' field; do
    [[ $field == 'branch refs/heads/'* ]] && printf '%s\n' "${field#branch refs/heads/}"
  done < <(git -C "$1" worktree list --porcelain -z 2>/dev/null)
  # The last field is rarely a branch line, and a non-zero status would fail a
  # pipeline under pipefail even when the caller found its match.
  return 0
}

# Names of the branches the sweep never deletes: the one the sweep compares
# against, the one origin/HEAD names, the one origin reports as its default when
# origin/HEAD is unset, and the usual names. A repository whose default is
# `develop` or `trunk` stays safe even when its primary checkout sits elsewhere.
default_branch_names_for() {
  local repository=$1 target=$2 remote_head symref
  printf '%s\n' main master
  target=${target#refs/remotes/origin/}
  target=${target#refs/heads/}
  [[ -z $target ]] || printf '%s\n' "$target"
  remote_head=$(git -C "$repository" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || true)
  if [[ -n $remote_head ]]; then
    printf '%s\n' "${remote_head#refs/remotes/origin/}"
  else
    # Asking origin takes one request, and a failure only means no extra name.
    symref=$(GIT_TERMINAL_PROMPT=0 timeout --signal=TERM --kill-after=5s 30s \
      git -C "$repository" -c credential.interactive=never ls-remote --symref origin HEAD 2>/dev/null |
      sed -n 's#^ref:[[:space:]]*refs/heads/\([^[:space:]]*\)[[:space:]]*HEAD$#\1#p' | head -n 1) || symref=''
    [[ -z $symref ]] || printf '%s\n' "$symref"
  fi
}

# Deletes integrated local branches that no worktree has checked out. The
# worktree pass runs first, because `wt remove` can delete the branch itself and
# a removal frees its branch for this pass. The default branch always stays.
sweep_branches() {
  local repository=$1 target=$2 slug=$3 common_git_dir name line ref head committed branch touched reflog written age current_checkouts
  local -A checked_out=() protected=()
  local -a lines=()

  while IFS= read -r name; do checked_out[$name]=1; done < <(checked_out_branches_for "$repository")
  while IFS= read -r name; do protected[$name]=1; done < <(default_branch_names_for "$repository" "$target")
  common_git_dir=$(git -C "$repository" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return
  mapfile -t lines < <(git -C "$repository" for-each-ref --format='%(refname)%09%(objectname)%09%(committerdate:unix)' refs/heads/)

  for line in "${lines[@]}"; do
    IFS=$'\t' read -r ref head committed <<< "$line"
    [[ $ref == refs/heads/* && $head =~ ^[0-9a-f]{40}$ && $committed =~ ^[0-9]+$ ]] || continue
    branch=${ref#refs/heads/}
    [[ -z ${checked_out[$branch]+present} && -z ${protected[$branch]+present} ]] || continue
    # A branch cut from main carries main's old commit date, so the age also
    # counts from the last write to the branch's own reflog.
    touched=$committed
    reflog="$common_git_dir/logs/refs/heads/$branch"
    if [[ -f $reflog ]]; then
      written=$(stat -c %Y -- "$reflog" 2>/dev/null || printf '0\n')
      ((written > touched)) && touched=$written
    fi
    age=$(((now - touched) / 86400))
    ((age >= stale_days)) || continue
    git check-ref-format "refs/heads/$branch" >/dev/null 2>&1 || continue

    if ! is_integrated "$repository" "$head" "$target" && ! is_github_integrated "$repository" "$head" "$branch" "$slug"; then
      printf 'branch-kept\t%s\tbranch=%s\treason=not-integrated\n' "$repository" "$branch"
      continue
    fi
    ((branch_ready_count += 1))
    if [[ $apply == false ]]; then
      printf 'branch-ready\t%s\tbranch=%s\tage_days=%d\tstate=integrated\n' "$repository" "$branch" "$age"
      continue
    fi
    # The proof above can take a while, and a person may have checked the branch
    # out since. Read the checkouts again, right before the delete.
    current_checkouts=$(checked_out_branches_for "$repository")
    if grep -Fxq -- "$branch" <<< "$current_checkouts"; then
      printf 'branch-kept\t%s\tbranch=%s\treason=checked-out\n' "$repository" "$branch"
      ((branch_ready_count -= 1))
      continue
    fi
    # The expected old value makes git refuse when the branch moved after the proof.
    if git -C "$repository" update-ref -d "refs/heads/$branch" "$head" 2>/dev/null; then
      # update-ref leaves the branch's upstream settings behind.
      git -C "$repository" config --remove-section "branch.$branch" >/dev/null 2>&1 || true
      ((branch_removed_count += 1))
      printf 'branch-removed\t%s\tbranch=%s\n' "$repository" "$branch"
    else
      record_error "$repository" "branch-delete-failed:$branch"
    fi
  done
}

inspect_repository() {
  local repository=$1 field path='' head='' branch='' locked=false primary=true
  local target created age status current_head removal i slug proof
  local -a paths=() heads=() branches=() locked_flags=()

  ((repo_count += 1))
  while IFS= read -r -d '' field; do
    if [[ -z $field ]]; then
      if [[ $primary == true ]]; then
        primary=false
      elif [[ -n $path && -e $path/.git && $head =~ ^[0-9a-f]{40}$ ]]; then
        paths+=("$path")
        heads+=("$head")
        branches+=("$branch")
        locked_flags+=("$locked")
        ((worktree_count += 1))
      fi
      path=''
      head=''
      branch=''
      locked=false
      continue
    fi

    case "$field" in
      'worktree '*) path=${field#worktree } ;;
      'HEAD '*) head=${field#HEAD } ;;
      'branch refs/heads/'*) branch=${field#branch refs/heads/} ;;
      locked*) locked=true ;;
    esac
  done < <(git -C "$repository" worktree list --porcelain -z 2>/dev/null)

  # Local-only repositories have no remote integration evidence to refresh.
  if ! git -C "$repository" remote get-url origin >/dev/null 2>&1; then
    for path in "${paths[@]}"; do
      keep "$path" no-origin
    done
    return
  fi
  if ! fetch_origin "$repository" --prune '+refs/heads/*:refs/remotes/origin/*'; then
    record_error "$repository" fetch-failed
    return
  fi
  slug=$(github_repository_for "$repository") || slug=''
  target=$(default_target_for "$repository") || {
    record_error "$repository" default-branch-missing
    return
  }

  for i in "${!paths[@]}"; do
    path=${paths[$i]}
    head=${heads[$i]}
    branch=${branches[$i]}
    locked=${locked_flags[$i]}
    created=$(created_time_for "$path")
    if ((created <= 0)); then
      keep "$path" unknown-age
      continue
    fi
    age=$(((now - created) / 86400))
    ((age >= stale_days)) || continue
    ((old_count += 1))

    # Interactive sessions retain their exact Worktree between turns.
    if [[ $branch =~ ^agent/session-[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$ ]]; then
      keep "$path" desktop-session
      continue
    fi

    if ! status=$(git -C "$path" status --porcelain=v1 --untracked-files=all 2>/dev/null); then
      record_error "$path" status-failed
      continue
    fi
    if [[ -n $status ]]; then
      keep "$path" dirty
      continue
    fi
    if has_live_claim "$path"; then
      keep "$path" claimed
      continue
    fi
    if has_live_process "$path"; then
      keep "$path" active-process
      continue
    fi
    if [[ $locked == true ]]; then
      keep "$path" locked
      continue
    fi
    if [[ -z $branch ]]; then
      keep "$path" detached
      continue
    fi
    proof=git
    if ! is_integrated "$repository" "$head" "$target"; then
      proof=github
    fi
    if [[ $proof == github ]] && ! is_github_integrated "$repository" "$head" "$branch" "$slug"; then
      keep "$path" not-integrated
      continue
    fi

    ((ready_count += 1))
    if [[ $apply == false ]]; then
      printf 'ready\t%s\tbranch=%s\tage_days=%d\tstate=integrated\n' "$path" "$branch" "$age"
      continue
    fi

    current_head=$(git -C "$path" rev-parse HEAD 2>/dev/null || true)
    if [[ $current_head != "$head" ]]; then
      keep "$path" changed
      continue
    fi
    if ! status=$(git -C "$path" status --porcelain=v1 --untracked-files=all 2>/dev/null); then
      record_error "$path" status-failed
      continue
    fi
    if [[ -n $status ]]; then
      keep "$path" dirty
      continue
    fi
    if has_live_claim "$path"; then
      keep "$path" claimed
      continue
    fi
    if [[ $proof == git ]] && ! is_integrated "$repository" "$head" "$target"; then
      keep "$path" changed
      continue
    fi
    if [[ $proof == github ]] && ! is_github_integrated "$repository" "$head" "$branch" "$slug"; then
      keep "$path" changed
      continue
    fi

    # Remote checks can take time. Recheck the local head, status, and claim at
    # removal, because writes may have landed during the remote call.
    if [[ $(git -C "$path" rev-parse HEAD 2>/dev/null) != "$head" ||
      $(git -C "$path" symbolic-ref --quiet --short HEAD 2>/dev/null) != "$branch" ]]; then
      keep "$path" changed
      continue
    fi
    if ! status=$(git -C "$path" status --porcelain=v1 --untracked-files=all 2>/dev/null); then
      record_error "$path" status-failed
      continue
    fi
    if [[ -n $status ]]; then
      keep "$path" dirty
      continue
    fi
    if has_live_claim "$path"; then
      keep "$path" claimed
      continue
    fi

    if has_live_process "$path"; then
      keep "$path" active-process
      continue
    fi

    if removal=$("$worktrunk_bin" -C "$repository" remove --foreground --format=json "$branch"); then
      ((removed_count += 1))
      printf 'removed\t%s\tbranch=%s\n' "$path" "$branch"
    else
      record_error "$path" worktrunk-remove-failed
      [[ -n $removal ]] && printf '%s\n' "$removal" >&2
    fi
  done

  sweep_branches "$repository" "$target" "$slug"
}

while IFS= read -r -d '' git_dir; do
  repository=${git_dir%/.git}
  common_git_dir=$(git -C "$repository" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || continue
  [[ -z ${seen_repositories[$common_git_dir]:-} ]] || continue
  seen_repositories[$common_git_dir]=1
  inspect_repository "$repository"
done < <(
  find "$scan_root" -mindepth 2 -maxdepth 4 \
    \( -type d \( -name node_modules -o -name vendor -o -name .cache -o -name .local \) -prune \) -o \
    \( -type d -name .git -print0 \)
)

printf 'summary\trepos=%d\tworktrees=%d\told=%d\tready=%d\tremoved=%d\tkept=%d\tbranches_ready=%d\tbranches_removed=%d\terrors=%d\n' \
  "$repo_count" "$worktree_count" "$old_count" "$ready_count" "$removed_count" "$kept_count" \
  "$branch_ready_count" "$branch_removed_count" "$error_count"

((error_count == 0))
