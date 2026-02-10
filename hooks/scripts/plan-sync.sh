#!/bin/bash
# Obsidian Plan Sync Hook - triggered on Write tool use

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

TRIGGER_TYPE="${1:-on_write}"
HOOK_INPUT=$(cat)

# Fast early exit
if [[ ! "$HOOK_INPUT" == *"plans"* ]] && [[ ! "$HOOK_INPUT" == *".claude"* ]]; then
  exit 0
fi

# Check jq
command -v jq &>/dev/null || exit 0

# Extract file path
FILE_PATH=$(echo "$HOOK_INPUT" | jq -r '.tool_input.file_path // empty')
[[ -z "$FILE_PATH" ]] && exit 0

# Load config
CONFIG_FILE=$(find_config) || exit 0

# Check enabled
[[ "$(get_config enabled true "$CONFIG_FILE")" == "false" ]] && exit 0

# Check trigger matches
SYNC_TRIGGER=$(get_config sync_trigger on_write "$CONFIG_FILE")
[[ "$SYNC_TRIGGER" != "$TRIGGER_TYPE" ]] && exit 0

# Check path matches
PLAN_PATHS=$(get_plan_paths "$CONFIG_FILE")
matches_plan_path "$FILE_PATH" "$PLAN_PATHS" || exit 0

# Sync (no open for automatic hooks)
DEST=$(sync_plan_file "$FILE_PATH" "$CONFIG_FILE" false) || exit 0

# Output JSON
jq -n --arg synced "$DEST" '{"hookSpecificOutput": {"synced": $synced}}'
