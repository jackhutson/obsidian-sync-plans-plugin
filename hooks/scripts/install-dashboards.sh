#!/bin/bash
# Install Dataview dashboard templates to Obsidian vault

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

CONFIG_FILE=$(find_config)
if [[ -z "$CONFIG_FILE" ]]; then
  echo "Error: No configuration found."
  echo "Run /obsidian-sync:configure first."
  exit 1
fi

VAULT_PATH=$(get_validated_vault_path "$CONFIG_FILE")
if [[ -z "$VAULT_PATH" ]]; then
  echo "Error: Vault not found. Run /obsidian-sync:configure to update."
  exit 1
fi

PLANS_FOLDER=$(get_config plans_folder "Claude Plans" "$CONFIG_FILE")
DEST="$VAULT_PATH/$PLANS_FOLDER"
mkdir -p "$DEST"

# Derive MOC filename from the last path component of PLANS_FOLDER
PLANS_FOLDER_BASENAME="$(basename "$PLANS_FOLDER")"
MOC_FILENAME="${PLANS_FOLDER_BASENAME} MOC.md"

# Clean up old _Dashboard.md if it exists
if [[ -f "$DEST/_Dashboard.md" ]]; then
  rm "$DEST/_Dashboard.md"
  echo "✓ Removed old _Dashboard.md"
fi

# Copy dashboard template as MOC
TEMPLATE="$PLUGIN_ROOT/templates/dashboard.md"
if [[ -f "$TEMPLATE" ]]; then
  cp "$TEMPLATE" "$DEST/$MOC_FILENAME"
  echo "✓ Installed: $DEST/$MOC_FILENAME"
else
  echo "Error: Template not found at $TEMPLATE"
  exit 1
fi

echo ""
echo "MOC installed! Open $MOC_FILENAME in your vault."
echo "Note: Requires Dataview plugin in Obsidian."

# Open in Obsidian
uri=$(build_obsidian_uri "$VAULT_PATH" "$PLANS_FOLDER/${PLANS_FOLDER_BASENAME} MOC")
open_uri "$uri"
