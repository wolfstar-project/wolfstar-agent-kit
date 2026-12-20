#!/usr/bin/env bash
# Derives the hook file list from the plugin manifest.
#
# `wolfstar-agent-kit/.claude-plugin/plugin.json` registers every hook. Claude
# Code reads it directly. The sync script, the drift check, and the opencode
# plugin derive their lists from it, so adding a hook there is the only edit.
#
# Source this file, then call the functions below.

# Prints every hook file the manifest registers, in manifest order, once each.
agent_context_manifest_hooks() {
  local manifest=$1
  jq -r '.hooks | to_entries[] | .value[] | .hooks[] | .command' "$manifest" \
    | sed 's#.*/##' \
    | awk 'NF && !seen[$0]++'
}

# Prints every sibling file the hooks source.
#
# The manifest never lists these, because they are not hooks. `check-config.sh`
# is the only one today, and every hook sources it.
agent_context_support_files() {
  local hooks_dir=$1 manifest=$2 hook_file
  while IFS= read -r hook_file; do
    [ -f "$hooks_dir/$hook_file" ] || continue
    sed -nE 's#^[[:space:]]*(source|\.)[[:space:]]+"?\$\(dirname "\$0"\)/([A-Za-z0-9._-]+)"?.*#\2#p' \
      "$hooks_dir/$hook_file"
  done < <(agent_context_manifest_hooks "$manifest") | awk 'NF && !seen[$0]++'
}

# Prints every file the install places in the hooks directory.
#
# Sourced files come first, so a partial install never leaves a hook without
# its loader.
agent_context_installed_hooks() {
  local hooks_dir=$1 manifest=$2
  agent_context_support_files "$hooks_dir" "$manifest"
  agent_context_manifest_hooks "$manifest"
}

# Marks a ~/.codex/hooks.json this sync owns. A file without it belongs to someone else.
agent_context_codex_hooks_marker='Managed by Wolfstar Agent Kit sync.'

# Renders the Codex hook file for one home.
#
# Codex trusts plugin hooks against a hash of the whole plugin, so every kit
# change would switch them off until a person reviews them again. User hooks
# are trusted against their definition only. This file points each definition
# at the scripts sync installs, so a script update keeps its trust.
agent_context_render_codex_hooks() {
  local source=$1 hooks_dir=$2 output=$3
  jq --arg dir "$hooks_dir" --arg marker "$agent_context_codex_hooks_marker" '
    .description = "\($marker) Edit wolfstar-agent-kit/hooks/codex.json in Wolfstar Agent Kit instead."
    | walk(if type == "object" and has("command") then .command |= (split("${CLAUDE_PLUGIN_ROOT}/hooks") | join($dir)) else . end)
  ' "$source" > "$output"
}

# Writes the Codex hook file for one home and keeps the hooks of other tools.
#
# Orca and other tools add their own hooks to ~/.codex/hooks.json. A hook group
# whose command runs a script from the kit hooks directory belongs to the kit.
# The merge replaces those groups and keeps every other group as it is.
agent_context_merge_codex_hooks() {
  local rendered=$1 existing=$2 hooks_dir=$3 output=$4
  if [ ! -e "$existing" ]; then
    cp "$rendered" "$output"
    return
  fi
  jq -e 'type == "object" and ((.hooks // {}) | type == "object")' "$existing" >/dev/null 2>&1 \
    || { printf '%s\n' "$existing is not a Codex hook file. Fix its JSON, then run the sync again." >&2; return 1; }
  jq --slurpfile kit "$rendered" --arg dir "$hooks_dir/" '
    def kit_group: any(.hooks[]?; (.command // "") | startswith($dir));
    $kit[0] as $k
    | (.hooks // {}) as $old
    | ([$old, $k.hooks] | map(keys) | add | unique) as $events
    | . + ($k | del(.hooks))
    | .hooks = (reduce $events[] as $event ({};
        .[$event] = ((($old[$event] // []) | map(select(kit_group | not))) + ($k.hooks[$event] // []))
        | if .[$event] == [] then del(.[$event]) else . end))
  ' "$existing" > "$output"
}

# Prints only the kit hook groups of a Codex hook file, for the drift check.
agent_context_kit_codex_hooks() {
  local path=$1 hooks_dir=$2
  jq -S --arg dir "$hooks_dir/" '
    def kit_group: any(.hooks[]?; (.command // "") | startswith($dir));
    {description, hooks: ((.hooks // {}) | map_values(map(select(kit_group))) | with_entries(select(.value != [])))}
  ' "$path"
}
