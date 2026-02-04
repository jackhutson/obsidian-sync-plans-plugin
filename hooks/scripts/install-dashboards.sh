#!/bin/bash
# Install Dataview dashboard templates to Obsidian vault

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

source "$SCRIPT_DIR/lib/common.sh"

CONFIG_FILE=$(find_config)
if [[ -z "$CONFIG_FILE" ]]; then
  echo "Error: No configuration found."
  echo "Run /obsidian-sync:configure first."
  exit 1
fi

VAULT_PATH=$(get_config vault_path "" "$CONFIG_FILE")
VAULT_PATH="${VAULT_PATH/#\~/$HOME}"
PLANS_FOLDER=$(get_config plans_folder "Claude Plans" "$CONFIG_FILE")

if [[ ! -d "$VAULT_PATH" ]]; then
  echo "Error: Vault not found at $VAULT_PATH"
  exit 1
fi

DEST="$VAULT_PATH/$PLANS_FOLDER"
mkdir -p "$DEST"

# Copy dashboard template
TEMPLATE="$PLUGIN_ROOT/templates/dashboard.md"
if [[ -f "$TEMPLATE" ]]; then
  cp "$TEMPLATE" "$DEST/_Dashboard.md"
  echo "✓ Installed: $DEST/_Dashboard.md"
else
  echo "Error: Template not found at $TEMPLATE"
  exit 1
fi

echo ""
echo "Dashboard installed! Open _Dashboard.md in your vault."
echo "Note: Requires Dataview plugin in Obsidian."

# Open in Obsidian
VAULT_NAME=$(basename "$VAULT_PATH")
open "obsidian://open?vault=$VAULT_NAME&file=$PLANS_FOLDER/_Dashboard" 2>/dev/null || true
