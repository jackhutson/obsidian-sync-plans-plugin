#!/bin/bash

# Obsidian Plan Sync - Task Complete Trigger
# Syncs plans when a task is marked as completed

# Read hook input from stdin
HOOK_INPUT=$(cat)

# Check for jq dependency
if ! command -v jq &> /dev/null; then
  exit 0
fi

# Check if task was marked as completed
STATUS=$(echo "$HOOK_INPUT" | jq -r '.tool_input.status // empty')
if [[ "$STATUS" != "completed" ]]; then
  exit 0
fi

# Load config
CONFIG_FILE="$PWD/.claude/obsidian-sync.local.md"
if [[ ! -f "$CONFIG_FILE" ]]; then
  CONFIG_FILE="$HOME/.claude/obsidian-sync.local.md"
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
  exit 0
fi

# Parse YAML value helper
parse_yaml_value() {
  local key="$1"
  local file="$2"
  local value
  value=$(sed -n '/^---$/,/^---$/p' "$file" | grep "^${key}:" | sed "s/^${key}: *//" | head -1)
  value="${value#\"}"
  value="${value%\"}"
  value="${value#\'}"
  value="${value%\'}"
  echo "$value"
}

# Check if enabled
ENABLED=$(parse_yaml_value "enabled" "$CONFIG_FILE")
if [[ "$ENABLED" == "false" ]]; then
  exit 0
fi

# Check sync_trigger is on_task_complete
SYNC_TRIGGER=$(parse_yaml_value "sync_trigger" "$CONFIG_FILE")
if [[ "$SYNC_TRIGGER" != "on_task_complete" ]]; then
  exit 0
fi

# Get config values
VAULT_PATH=$(parse_yaml_value "vault_path" "$CONFIG_FILE")
PLANS_FOLDER=$(parse_yaml_value "plans_folder" "$CONFIG_FILE")
PLANS_FOLDER="${PLANS_FOLDER:-Claude Plans}"

# Validate vault path
VAULT_PATH="${VAULT_PATH/#\~/$HOME}"
if [[ -z "$VAULT_PATH" ]] || [[ ! -d "$VAULT_PATH" ]]; then
  exit 0
fi

# Parse plan_paths array
parse_yaml_array() {
  local key="$1"
  local file="$2"
  sed -n '/^---$/,/^---$/p' "$file" | sed -n "/^${key}:$/,/^[^ ]/p" | grep "^  - " | sed 's/^  - //'
}

PLAN_PATHS=$(parse_yaml_array "plan_paths" "$CONFIG_FILE")
if [[ -z "$PLAN_PATHS" ]]; then
  PLAN_PATHS="~/.claude/plans/*.md
.claude/plans/*.md"
fi

# Create destination folder
DEST_FOLDER="$VAULT_PATH/$PLANS_FOLDER"
mkdir -p "$DEST_FOLDER" 2>/dev/null || exit 0

# Get tags
TAGS=$(parse_yaml_array "tags" "$CONFIG_FILE")
if [[ -z "$TAGS" ]]; then
  TAGS="claude-code
plan
auto-synced"
fi

# Sync all matching plan files
SYNCED_COUNT=0

while IFS= read -r pattern; do
  [[ -z "$pattern" ]] && continue

  # Expand pattern
  expanded_pattern="${pattern/#\~/$HOME}"
  if [[ "$expanded_pattern" != /* ]]; then
    expanded_pattern="$PWD/$expanded_pattern"
  fi

  # Find matching files
  for plan_file in $expanded_pattern; do
    [[ ! -f "$plan_file" ]] && continue

    # Read content
    PLAN_CONTENT=$(cat "$plan_file")

    # Generate timestamps
    SYNCED_TIME=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    # Check for existing frontmatter
    HAS_FRONTMATTER=false
    if [[ "$PLAN_CONTENT" =~ ^---($|[[:space:]]) ]]; then
      HAS_FRONTMATTER=true
      CREATED_TIME=$(echo "$PLAN_CONTENT" | sed -n '/^---$/,/^---$/p' | grep '^created:' | sed 's/created: *//' | head -1)
    fi
    CREATED_TIME="${CREATED_TIME:-$SYNCED_TIME}"

    # Get git info
    PROJECT_NAME=""
    BRANCH_NAME=""
    if GIT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null); then
      PROJECT_NAME=$(basename "$GIT_ROOT")
      BRANCH_NAME=$(git branch --show-current 2>/dev/null || echo "")
    fi

    # Build frontmatter
    FRONTMATTER="---
created: $CREATED_TIME
source: $plan_file
synced: $SYNCED_TIME
sync_trigger: task_complete
working_dir: $PWD"

    if [[ -n "$PROJECT_NAME" ]]; then
      FRONTMATTER="$FRONTMATTER
project: $PROJECT_NAME"
    fi

    if [[ -n "$BRANCH_NAME" ]]; then
      FRONTMATTER="$FRONTMATTER
branch: $BRANCH_NAME"
    fi

    FRONTMATTER="$FRONTMATTER
tags:"
    while IFS= read -r tag; do
      [[ -n "$tag" ]] && FRONTMATTER="$FRONTMATTER
  - $tag"
    done <<< "$TAGS"
    FRONTMATTER="$FRONTMATTER
---"

    # Remove existing frontmatter
    if [[ "$HAS_FRONTMATTER" == "true" ]]; then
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

    # Write to destination
    FILENAME=$(basename "$plan_file")
    DEST_PATH="$DEST_FOLDER/$FILENAME"
    echo "$FRONTMATTER

$CONTENT_BODY" > "$DEST_PATH" 2>/dev/null && ((SYNCED_COUNT++))
  done
done <<< "$PLAN_PATHS"

# Output result
if [[ $SYNCED_COUNT -gt 0 ]]; then
  jq -n --argjson count "$SYNCED_COUNT" '{"hookSpecificOutput": {"synced_on_task_complete": $count}}'
fi

exit 0
