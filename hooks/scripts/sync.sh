#!/bin/bash
# Manual sync command for obsidian-sync plugin

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

SYNC_ALL=false
OPEN_AFTER=true  # Open in Obsidian for manual sync
DRY_RUN=false

# Parse args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) SYNC_ALL=true; shift ;;
    --no-open) OPEN_AFTER=false; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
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

VAULT_PATH=$(get_validated_vault_path "$CONFIG_FILE")
if [[ -z "$VAULT_PATH" ]]; then
  echo "Error: Vault not found. Run /obsidian-sync:configure to update."
  exit 1
fi

SYNCED=0
ERRORS=0
LAST_SYNCED=""

if [[ "$SYNC_ALL" == "true" ]]; then
  [[ "$DRY_RUN" == "true" ]] && echo "Dry run — no files will be written."
  echo "Syncing all plans..."
  result=$(sync_all_plan_files "$CONFIG_FILE" false "$DRY_RUN")
  IFS=: read -r SYNCED ERRORS LAST_SYNCED <<< "$result"
else
  # Find current session's plan (most recent in ~/.claude/plans/)
  PLANS_DIR="$HOME/.claude/plans"
  if [[ -d "$PLANS_DIR" ]]; then
    # shellcheck disable=SC2012
    LATEST=$(ls -t "$PLANS_DIR"/*.md 2>/dev/null | head -1)
    if [[ -n "$LATEST" ]]; then
      if [[ "$DRY_RUN" == "true" ]]; then
        echo "[dry-run] Would sync: $(basename "$LATEST")"
        SYNCED=1
      elif dest=$(sync_plan_file "$LATEST" "$CONFIG_FILE" "$OPEN_AFTER" "$VAULT_PATH"); then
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
if [[ "$SYNC_ALL" == "true" ]] && [[ "$OPEN_AFTER" == "true" ]] && [[ -n "$LAST_SYNCED" ]] && [[ "$DRY_RUN" != "true" ]]; then
  PLANS_FOLDER=$(get_config plans_folder "Claude Plans" "$CONFIG_FILE")
  uri=$(build_obsidian_uri "$VAULT_PATH" "$PLANS_FOLDER")
  open_uri "$uri"
fi
