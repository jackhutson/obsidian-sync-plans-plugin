#!/bin/bash

# Obsidian Plan Sync Hook
# Syncs Claude Code plan files to an Obsidian vault with YAML frontmatter

# Don't use strict mode - we want to handle errors gracefully
# and exit silently for non-matching files

# Get trigger type from argument (default: on_write)
TRIGGER_TYPE="${1:-on_write}"

# Read hook input from stdin first (fast, no dependencies)
HOOK_INPUT=$(cat)

# Fast early exit: check if input contains plan-related paths before jq parsing
# This avoids jq overhead for non-plan file writes
if [[ ! "$HOOK_INPUT" == *"plans"* ]] && [[ ! "$HOOK_INPUT" == *".claude"* ]]; then
  exit 0
fi

# Check for jq dependency
if ! command -v jq &> /dev/null; then
  echo "Warning: jq is required but not installed" >&2
  exit 0
fi

# Extract file path from hook input
FILE_PATH=$(echo "$HOOK_INPUT" | jq -r '.tool_input.file_path // empty')

# Exit silently if no file path
if [[ -z "$FILE_PATH" ]]; then
  exit 0
fi

# Expand ~ in file path for comparison
EXPANDED_PATH="${FILE_PATH/#\~/$HOME}"

# Load config from .claude/obsidian-sync.local.md (check project first, then global)
CONFIG_FILE="$PWD/.claude/obsidian-sync.local.md"
if [[ ! -f "$CONFIG_FILE" ]]; then
  CONFIG_FILE="$HOME/.claude/obsidian-sync.local.md"
fi

# Exit silently if no config exists
if [[ ! -f "$CONFIG_FILE" ]]; then
  exit 0
fi

# Parse YAML frontmatter from config file
parse_yaml_value() {
  local key="$1"
  local file="$2"
  local value
  # Extract value between --- markers, then find the key
  value=$(sed -n '/^---$/,/^---$/p' "$file" | grep "^${key}:" | sed "s/^${key}: *//" | head -1)
  # Remove surrounding quotes if present
  value="${value#\"}"
  value="${value%\"}"
  value="${value#\'}"
  value="${value%\'}"
  echo "$value"
}

parse_yaml_array() {
  local key="$1"
  local file="$2"
  # Extract array items (lines starting with "  - " after the key)
  sed -n '/^---$/,/^---$/p' "$file" | sed -n "/^${key}:$/,/^[^ ]/p" | grep "^  - " | sed 's/^  - //'
}

# Check if enabled first (fast exit)
ENABLED=$(parse_yaml_value "enabled" "$CONFIG_FILE")
if [[ "$ENABLED" == "false" ]]; then
  exit 0
fi

# Check sync_trigger matches this hook's trigger type
SYNC_TRIGGER=$(parse_yaml_value "sync_trigger" "$CONFIG_FILE")
SYNC_TRIGGER="${SYNC_TRIGGER:-on_write}"  # Default to on_write for backwards compatibility

if [[ "$SYNC_TRIGGER" != "$TRIGGER_TYPE" ]]; then
  exit 0
fi

# Get plan paths from config (with defaults)
PLAN_PATHS=$(parse_yaml_array "plan_paths" "$CONFIG_FILE")
if [[ -z "$PLAN_PATHS" ]]; then
  # Default paths: global ~/.claude/plans and project-local .claude/plans
  PLAN_PATHS="~/.claude/plans/*.md
.claude/plans/*.md"
fi

# Check if file matches any configured plan path pattern
matches_plan_path() {
  local file_path="$1"
  local expanded_file="${file_path/#\~/$HOME}"

  while IFS= read -r pattern; do
    [[ -z "$pattern" ]] && continue

    # Expand ~ in pattern
    local expanded_pattern="${pattern/#\~/$HOME}"

    # Handle relative paths (resolve from PWD)
    if [[ "$expanded_pattern" != /* ]]; then
      expanded_pattern="$PWD/$expanded_pattern"
    fi

    # Convert glob pattern to regex for matching
    # Replace * with .* and escape other special chars
    local regex_pattern=$(echo "$expanded_pattern" | sed 's/\./\\./g; s/\*/.*/g')

    if [[ "$expanded_file" =~ ^${regex_pattern}$ ]]; then
      return 0
    fi
  done <<< "$PLAN_PATHS"

  return 1
}

# Exit silently if file doesn't match any plan path
if ! matches_plan_path "$FILE_PATH"; then
  exit 0
fi

VAULT_PATH=$(parse_yaml_value "vault_path" "$CONFIG_FILE")
PLANS_FOLDER=$(parse_yaml_value "plans_folder" "$CONFIG_FILE")

# Default values
PLANS_FOLDER="${PLANS_FOLDER:-Claude Plans}"

# Validate vault path exists
if [[ -z "$VAULT_PATH" ]] || [[ ! -d "$VAULT_PATH" ]]; then
  echo "Warning: Obsidian vault path not found or not set: $VAULT_PATH" >&2
  exit 0
fi

# Validate plans folder name (prevent path traversal)
if [[ "$PLANS_FOLDER" == *".."* ]] || [[ "$PLANS_FOLDER" == /* ]]; then
  echo "Warning: Invalid plans folder name: $PLANS_FOLDER" >&2
  exit 0
fi

# Create plans folder if needed
DEST_FOLDER="$VAULT_PATH/$PLANS_FOLDER"
if [[ ! -d "$DEST_FOLDER" ]]; then
  mkdir -p "$DEST_FOLDER" 2>/dev/null || {
    echo "Warning: Could not create plans folder: $DEST_FOLDER" >&2
    exit 0
  }
fi

# Check if source file exists
if [[ ! -f "$EXPANDED_PATH" ]]; then
  echo "Warning: Source plan file not found: $EXPANDED_PATH" >&2
  exit 0
fi

# Read source plan file
PLAN_CONTENT=$(cat "$EXPANDED_PATH")

# Gather project context from environment
WORKING_DIR="$PWD"
PROJECT_NAME=""
BRANCH_NAME=""

# Try to get git info (may fail if not in a git repo)
if GIT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null); then
  PROJECT_NAME=$(basename "$GIT_ROOT")
  BRANCH_NAME=$(git branch --show-current 2>/dev/null || echo "")
fi

# Generate timestamps
SYNCED_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Check if file already has frontmatter
HAS_FRONTMATTER=false
if [[ "$PLAN_CONTENT" =~ ^---($|[[:space:]]) ]]; then
  HAS_FRONTMATTER=true
fi

# Extract original created time if frontmatter exists
if [[ "$HAS_FRONTMATTER" == "true" ]]; then
  CREATED_TIME=$(echo "$PLAN_CONTENT" | sed -n '/^---$/,/^---$/p' | grep '^created:' | sed 's/created: *//' | head -1)
fi

# If no created time found, use current time
if [[ -z "$CREATED_TIME" ]]; then
  CREATED_TIME="$SYNCED_TIME"
fi

# Get tags from config
TAGS=$(parse_yaml_array "tags" "$CONFIG_FILE")
if [[ -z "$TAGS" ]]; then
  TAGS="claude-code
plan
auto-synced"
fi

# Build YAML frontmatter
FRONTMATTER="---
created: $CREATED_TIME
source: $FILE_PATH
synced: $SYNCED_TIME
working_dir: $WORKING_DIR"

# Add project and branch only if in a git repo
if [[ -n "$PROJECT_NAME" ]]; then
  FRONTMATTER="$FRONTMATTER
project: $PROJECT_NAME"
fi

if [[ -n "$BRANCH_NAME" ]]; then
  FRONTMATTER="$FRONTMATTER
branch: $BRANCH_NAME"
fi

# Add tags
FRONTMATTER="$FRONTMATTER
tags:"
while IFS= read -r tag; do
  if [[ -n "$tag" ]]; then
    FRONTMATTER="$FRONTMATTER
  - $tag"
  fi
done <<< "$TAGS"
FRONTMATTER="$FRONTMATTER
---"

# Remove existing frontmatter if present, then prepend new frontmatter
if [[ "$HAS_FRONTMATTER" == "true" ]]; then
  # Remove old frontmatter (everything between first --- and second ---)
  CONTENT_BODY=$(echo "$PLAN_CONTENT" | awk '
    BEGIN { in_frontmatter=0; found_end=0 }
    /^---$/ {
      if (in_frontmatter == 0) { in_frontmatter=1; next }
      else { found_end=1; next }
    }
    found_end == 1 { print }
  ')
else
  CONTENT_BODY="$PLAN_CONTENT"
fi

# Combine frontmatter and content
FINAL_CONTENT="$FRONTMATTER

$CONTENT_BODY"

# Get filename from source path
FILENAME=$(basename "$EXPANDED_PATH")
DEST_PATH="$DEST_FOLDER/$FILENAME"

# Write to destination
echo "$FINAL_CONTENT" > "$DEST_PATH" 2>/dev/null || {
  echo "Warning: Could not write to destination: $DEST_PATH" >&2
  exit 0
}

# Output success JSON
jq -n --arg synced "$DEST_PATH" '{"hookSpecificOutput": {"synced": $synced}}'

exit 0
