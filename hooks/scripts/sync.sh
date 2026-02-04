#!/bin/bash
# Manual sync command for obsidian-sync plugin

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

SYNC_ALL=false
OPEN_AFTER=true  # Open in Obsidian for manual sync

# Parse args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) SYNC_ALL=true; shift ;;
    --no-open) OPEN_AFTER=false; shift ;;
    *) shift ;;
  esac
done

# Load config
CONFIG_FILE=$(find_config)
if [[ -z "$CONFIG_FILE" ]]; then
  echo "Error: No configuration found."
  echo "Run /obsidian-sync:configure to set up."
  exit 1
fi

VAULT_PATH=$(get_config vault_path "" "$CONFIG_FILE")
VAULT_PATH="${VAULT_PATH/#\~/$HOME}"

if [[ ! -d "$VAULT_PATH" ]]; then
  echo "Error: Vault not found at $VAULT_PATH"
  exit 1
fi

SYNCED=0
ERRORS=0
LAST_SYNCED=""

if [[ "$SYNC_ALL" == "true" ]]; then
  echo "Syncing all plans..."
  while IFS= read -r pattern; do
    [[ -z "$pattern" ]] && continue
    expanded="${pattern/#\~/$HOME}"
    [[ "$expanded" != /* ]] && expanded="$PWD/$expanded"
    for file in $expanded; do
      if [[ -f "$file" ]]; then
        if dest=$(sync_plan_file "$file" "$CONFIG_FILE" false); then
          echo "  ✓ $(basename "$file")"
          ((SYNCED++))
          LAST_SYNCED="$dest"
        else
          echo "  ✗ $(basename "$file")"
          ((ERRORS++))
        fi
      fi
    done
  done <<< "$(get_plan_paths "$CONFIG_FILE")"
else
  # Find current session's plan (most recent in ~/.claude/plans/)
  PLANS_DIR="$HOME/.claude/plans"
  if [[ -d "$PLANS_DIR" ]]; then
    LATEST=$(ls -t "$PLANS_DIR"/*.md 2>/dev/null | head -1)
    if [[ -n "$LATEST" ]]; then
      if dest=$(sync_plan_file "$LATEST" "$CONFIG_FILE" "$OPEN_AFTER"); then
        echo "✓ Synced: $(basename "$LATEST")"
        SYNCED=1
        LAST_SYNCED="$dest"
      else
        echo "✗ Failed to sync: $(basename "$LATEST")"
        ERRORS=1
      fi
    else
      echo "No plan files found in $PLANS_DIR"
    fi
  else
    echo "Plans directory not found: $PLANS_DIR"
  fi
fi

echo ""
echo "Summary: $SYNCED synced, $ERRORS errors"

# Open last synced file in Obsidian (only for --all if requested)
if [[ "$SYNC_ALL" == "true" ]] && [[ "$OPEN_AFTER" == "true" ]] && [[ -n "$LAST_SYNCED" ]]; then
  VAULT_NAME=$(basename "$VAULT_PATH")
  PLANS_FOLDER=$(get_config plans_folder "Claude Plans" "$CONFIG_FILE")
  # Open the plans folder instead of individual file
  open "obsidian://open?vault=$VAULT_NAME&file=$PLANS_FOLDER" 2>/dev/null || true
fi
