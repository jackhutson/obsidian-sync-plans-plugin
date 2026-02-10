#!/bin/bash
# Interactive configuration for obsidian-sync plugin

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

echo "=== Obsidian Sync Configuration ==="
echo ""

# Check for existing config
PROJECT_CONFIG="$PWD/.claude/obsidian-sync.local.md"
GLOBAL_CONFIG="$HOME/.claude/obsidian-sync.local.md"

if [[ -f "$PROJECT_CONFIG" ]]; then
  echo "Found project config: $PROJECT_CONFIG"
  EXISTING_CONFIG="$PROJECT_CONFIG"
elif [[ -f "$GLOBAL_CONFIG" ]]; then
  echo "Found global config: $GLOBAL_CONFIG"
  EXISTING_CONFIG="$GLOBAL_CONFIG"
else
  EXISTING_CONFIG=""
fi

# Load defaults from existing config
if [[ -n "$EXISTING_CONFIG" ]]; then
  DEFAULT_VAULT=$(parse_yaml_value "vault_path" "$EXISTING_CONFIG")
  DEFAULT_FOLDER=$(parse_yaml_value "plans_folder" "$EXISTING_CONFIG")
  DEFAULT_TRIGGER=$(parse_yaml_value "sync_trigger" "$EXISTING_CONFIG")
  DEFAULT_ENABLED=$(parse_yaml_value "enabled" "$EXISTING_CONFIG")
  echo ""
  echo "Current settings:"
  echo "  Vault: $DEFAULT_VAULT"
  echo "  Folder: $DEFAULT_FOLDER"
  echo "  Trigger: $DEFAULT_TRIGGER"
  echo "  Enabled: $DEFAULT_ENABLED"
  echo ""
fi

DEFAULT_VAULT="${DEFAULT_VAULT:-}"
DEFAULT_FOLDER="${DEFAULT_FOLDER:-Claude Plans}"
DEFAULT_TRIGGER="${DEFAULT_TRIGGER:-on_write}"
DEFAULT_ENABLED="${DEFAULT_ENABLED:-true}"

# Prompt for vault path
echo -n "Obsidian vault path [$DEFAULT_VAULT]: "
read -r VAULT_PATH
VAULT_PATH="${VAULT_PATH:-$DEFAULT_VAULT}"

# Expand ~ and validate
VAULT_PATH="${VAULT_PATH/#\~/$HOME}"
if [[ -z "$VAULT_PATH" ]]; then
  echo "Error: Vault path is required" >&2
  exit 1
fi

if [[ ! -d "$VAULT_PATH" ]]; then
  echo -n "Vault doesn't exist. Create it? (y/n): "
  read -r CREATE
  if [[ "$CREATE" == "y" ]]; then
    mkdir -p "$VAULT_PATH" || { echo "Failed to create vault" >&2; exit 1; }
  else
    echo "Aborted" >&2
    exit 1
  fi
fi

# Prompt for plans folder
echo -n "Plans folder name [$DEFAULT_FOLDER]: "
read -r PLANS_FOLDER
PLANS_FOLDER="${PLANS_FOLDER:-$DEFAULT_FOLDER}"

# Prompt for sync trigger
echo ""
echo "Sync trigger options:"
echo "  1) on_write - Sync on every plan file write"
echo "  2) on_task_complete - Sync when tasks complete"
echo "  3) on_session_end - Sync when session ends"
echo "  4) manual - Only via /obsidian-sync:sync"
echo -n "Choose trigger [1-4, default matches '$DEFAULT_TRIGGER']: "
read -r TRIGGER_CHOICE

case "$TRIGGER_CHOICE" in
  1) SYNC_TRIGGER="on_write" ;;
  2) SYNC_TRIGGER="on_task_complete" ;;
  3) SYNC_TRIGGER="on_session_end" ;;
  4) SYNC_TRIGGER="manual" ;;
  *) SYNC_TRIGGER="$DEFAULT_TRIGGER" ;;
esac

# Prompt for scope
echo ""
echo -n "Save as (p)roject or (g)lobal config? [p/g]: "
read -r SCOPE
if [[ "$SCOPE" == "g" ]]; then
  CONFIG_PATH="$GLOBAL_CONFIG"
  mkdir -p "$HOME/.claude"
else
  CONFIG_PATH="$PROJECT_CONFIG"
  mkdir -p "$PWD/.claude"
fi

# Convert vault path back to ~ for portability
DISPLAY_VAULT="${VAULT_PATH/#$HOME/~}"

# Write config
if ! cat > "$CONFIG_PATH" << EOF
---
vault_path: "$DISPLAY_VAULT"
plans_folder: "$PLANS_FOLDER"
enabled: true
sync_trigger: "$SYNC_TRIGGER"
plan_paths:
  - ~/.claude/plans/*.md
  - .claude/plans/*.md
tags:
  - claude-code
  - plan
  - auto-synced
---

# Obsidian Sync Configuration

Configured on $(date -u +"%Y-%m-%dT%H:%M:%SZ")

## Settings

- **Vault Path**: $DISPLAY_VAULT
- **Plans Folder**: $PLANS_FOLDER
- **Sync Trigger**: $SYNC_TRIGGER
EOF
then
  echo "Error: Failed to write config to $CONFIG_PATH" >&2
  exit 1
fi

echo ""
echo "Configuration saved to: $CONFIG_PATH"
echo ""
echo "To sync plans manually: /obsidian-sync:sync"
echo "To sync all plans: /obsidian-sync:sync --all"
