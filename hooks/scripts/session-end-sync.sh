#!/bin/bash
# Obsidian Plan Sync - Session End Trigger

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

cat >/dev/null  # Consume stdin

CONFIG_FILE=$(find_config) || exit 0
[[ "$(get_config enabled true "$CONFIG_FILE")" == "false" ]] && exit 0
[[ "$(get_config sync_trigger on_write "$CONFIG_FILE")" != "on_session_end" ]] && exit 0

VAULT_PATH=$(get_config vault_path "" "$CONFIG_FILE")
VAULT_PATH="${VAULT_PATH/#\~/$HOME}"
[[ ! -d "$VAULT_PATH" ]] && exit 0

SYNCED=0
while IFS= read -r pattern; do
  [[ -z "$pattern" ]] && continue
  expanded="${pattern/#\~/$HOME}"
  [[ "$expanded" != /* ]] && expanded="$PWD/$expanded"
  for file in $expanded; do
    [[ -f "$file" ]] && sync_plan_file "$file" "$CONFIG_FILE" false >/dev/null && ((SYNCED++))
  done
done <<< "$(get_plan_paths "$CONFIG_FILE")"

[[ $SYNCED -gt 0 ]] && jq -n --argjson count "$SYNCED" '{"hookSpecificOutput": {"synced_on_session_end": $count}}'
exit 0
