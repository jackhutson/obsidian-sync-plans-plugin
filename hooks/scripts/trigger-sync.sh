#!/bin/bash
# Generic trigger-based sync hook
# Usage: trigger-sync.sh <trigger_name>
# For on_task_complete: reads stdin JSON, checks status=completed
# For on_session_end: consumes stdin

TRIGGER_NAME="${1:?Usage: trigger-sync.sh <trigger_name>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

HOOK_INPUT=$(cat)

# on_task_complete needs jq to check status=completed
if [[ "$TRIGGER_NAME" == "on_task_complete" ]]; then
  command -v jq &>/dev/null || exit 0
  STATUS=$(echo "$HOOK_INPUT" | jq -r '.tool_input.status // empty')
  [[ "$STATUS" != "completed" ]] && exit 0
fi

CONFIG_FILE=$(find_config) || exit 0
[[ "$(get_config enabled true "$CONFIG_FILE")" == "false" ]] && exit 0
[[ "$(get_config sync_trigger on_write "$CONFIG_FILE")" != "$TRIGGER_NAME" ]] && exit 0

get_validated_vault_path "$CONFIG_FILE" >/dev/null || exit 0

result=$(sync_all_plan_files "$CONFIG_FILE" false false)
IFS=: read -r SYNCED _ _ <<< "$result"

[[ "$SYNCED" -gt 0 ]] && jq -n --argjson count "$SYNCED" \
  --arg key "synced_${TRIGGER_NAME}" '{"hookSpecificOutput": {($key): $count}}'
exit 0
