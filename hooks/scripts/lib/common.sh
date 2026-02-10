#!/bin/bash
# hooks/scripts/lib/common.sh
# Shared functions for obsidian-sync plugin

# Find config file (project first, then global)
find_config() {
  local config="$PWD/.claude/obsidian-sync.local.md"
  if [[ ! -f "$config" ]]; then
    config="$HOME/.claude/obsidian-sync.local.md"
  fi
  if [[ -f "$config" ]]; then
    echo "$config"
    return 0
  fi
  return 1
}

# Parse single YAML value from frontmatter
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

# Parse YAML array from frontmatter
parse_yaml_array() {
  local key="$1"
  local file="$2"
  sed -n '/^---$/,/^---$/p' "$file" | sed -n "/^${key}:$/,/^[^ ]/p" | grep "^  - " | sed 's/^  - //'
}

# Get config value with default
get_config() {
  local key="$1"
  local default="$2"
  local config_file="$3"
  local value
  value=$(parse_yaml_value "$key" "$config_file")
  echo "${value:-$default}"
}

# Get plan paths with defaults
get_plan_paths() {
  local config_file="$1"
  local paths
  paths=$(parse_yaml_array "plan_paths" "$config_file")
  if [[ -z "$paths" ]]; then
    echo "$HOME/.claude/plans/*.md"
    echo ".claude/plans/*.md"
  else
    echo "$paths"
  fi
}

# Get tags with defaults
get_tags() {
  local config_file="$1"
  local tags
  tags=$(parse_yaml_array "tags" "$config_file")
  if [[ -z "$tags" ]]; then
    echo "claude-code"
    echo "plan"
    echo "auto-synced"
  else
    echo "$tags"
  fi
}

# Load and validate vault path from config. Prints expanded path on success.
# Args: config_file
get_validated_vault_path() {
  local config_file="$1"
  local vault_path
  vault_path=$(get_config vault_path "" "$config_file")
  vault_path="${vault_path/#\~/$HOME}"
  if [[ -z "$vault_path" ]] || [[ ! -d "$vault_path" ]]; then
    return 1
  fi
  echo "$vault_path"
}

# Percent-encode a string for use in URIs
percent_encode() {
  local string="$1"
  local encoded=""
  local i char
  for (( i=0; i<${#string}; i++ )); do
    char="${string:i:1}"
    case "$char" in
      [a-zA-Z0-9._~/-]) encoded+="$char" ;;
      *) encoded+=$(printf '%%%02X' "'$char") ;;
    esac
  done
  printf '%s' "$encoded"
}

# Build an obsidian:// URI for opening a file in a vault
# Args: vault_path file_path (relative to vault root)
build_obsidian_uri() {
  local vault_path="$1"
  local file_path="$2"
  local vault_name
  vault_name=$(basename "$vault_path")
  local encoded_vault encoded_file
  encoded_vault=$(percent_encode "$vault_name")
  encoded_file=$(percent_encode "$file_path")
  printf '%s' "obsidian://open?vault=${encoded_vault}&file=${encoded_file}"
}

# Open a URI with the platform-appropriate command
open_uri() {
  local uri="$1"
  case "$(uname -s)" in
    Darwin)  open "$uri" 2>/dev/null || true ;;
    Linux)   xdg-open "$uri" 2>/dev/null || true ;;
    MINGW*|MSYS*|CYGWIN*) start "" "$uri" 2>/dev/null || true ;;
    *)       return 0 ;;
  esac
}

# Check if file matches any plan path pattern
matches_plan_path() {
  local file_path="$1"
  local plan_paths="$2"
  local expanded_file="${file_path/#\~/$HOME}"

  while IFS= read -r pattern; do
    [[ -z "$pattern" ]] && continue
    local expanded_pattern="${pattern/#\~/$HOME}"
    if [[ "$expanded_pattern" != /* ]]; then
      expanded_pattern="$PWD/$expanded_pattern"
    fi
    local regex_pattern
    regex_pattern=$(printf '%s' "$expanded_pattern" | sed 's/\./\\./g; s/\*/.*/g')
    if [[ "$expanded_file" =~ ^${regex_pattern}$ ]]; then
      return 0
    fi
  done <<< "$plan_paths"
  return 1
}

# Sync all plan files matching configured paths
# Args: config_file [open_after] [dry_run]
# Prints synced count to stdout. Individual results to stderr.
sync_all_plan_files() {
  local config_file="$1"
  local open_after="${2:-false}"
  local dry_run="${3:-false}"
  local synced=0 errors=0 last_synced=""

  local vault_path
  vault_path=$(get_validated_vault_path "$config_file") || {
    printf '0:0:'
    return
  }

  while IFS= read -r pattern; do
    [[ -z "$pattern" ]] && continue
    local expanded="${pattern/#\~/$HOME}"
    [[ "$expanded" != /* ]] && expanded="$PWD/$expanded"

    # Use nullglob to handle no-match gracefully
    local files=()
    local old_nullglob
    old_nullglob=$(shopt -p nullglob 2>/dev/null || true)
    shopt -s nullglob
    # shellcheck disable=SC2206
    files=( $expanded )
    eval "$old_nullglob"

    local file
    for file in "${files[@]}"; do
      if [[ -f "$file" ]]; then
        if [[ "$dry_run" == "true" ]]; then
          echo "  [dry-run] $(basename "$file")" >&2
          synced=$((synced + 1))
        elif dest=$(sync_plan_file "$file" "$config_file" false "$vault_path"); then
          echo "  ✓ $(basename "$file")" >&2
          synced=$((synced + 1))
          last_synced="$dest"
        else
          echo "  ✗ $(basename "$file")" >&2
          errors=$((errors + 1))
        fi
      fi
    done
  done <<< "$(get_plan_paths "$config_file")"

  # Return counts as colon-separated: synced:errors:last_synced
  printf '%d:%d:%s' "$synced" "$errors" "$last_synced"
}

# Sync a single plan file to vault
# Args: source_file config_file [open_after] [vault_path]
sync_plan_file() {
  local source_file="$1"
  local config_file="$2"
  local open_after="${3:-false}"
  local vault_path="${4:-}"

  local expanded_path="${source_file/#\~/$HOME}"

  # Derive vault_path from config if not provided
  if [[ -z "$vault_path" ]]; then
    vault_path=$(get_config "vault_path" "" "$config_file")
    vault_path="${vault_path/#\~/$HOME}"
  fi
  local plans_folder
  plans_folder=$(get_config "plans_folder" "Claude Plans" "$config_file")

  # Validate
  if [[ -z "$vault_path" ]] || [[ ! -d "$vault_path" ]]; then
    echo "Error: Vault path not found: $vault_path" >&2
    return 1
  fi

  if [[ ! -f "$expanded_path" ]]; then
    echo "Error: Source file not found: $expanded_path" >&2
    return 1
  fi

  # Create destination folder
  local dest_folder="$vault_path/$plans_folder"
  mkdir -p "$dest_folder" 2>/dev/null || {
    echo "Error: Could not create folder: $dest_folder" >&2
    return 1
  }

  # Read content
  local content
  content=$(cat "$expanded_path")
  local synced_time
  synced_time=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

  # Check for existing frontmatter
  local has_frontmatter=false
  local created_time=""
  if [[ "$content" =~ ^---($|[[:space:]]) ]]; then
    has_frontmatter=true
    created_time=$(printf '%s\n' "$content" | sed -n '/^---$/,/^---$/p' | grep '^created:' | sed 's/created: *//' | head -1)
  fi
  created_time="${created_time:-$synced_time}"

  # Get git info
  local project_name="" branch_name="" git_root
  if git_root=$(git rev-parse --show-toplevel 2>/dev/null); then
    project_name=$(basename "$git_root")
    branch_name=$(git branch --show-current 2>/dev/null || echo "")
  fi

  # Build frontmatter (values quoted for YAML safety)
  local frontmatter="---
created: \"$created_time\"
source: \"$source_file\"
synced: \"$synced_time\"
working_dir: \"$PWD\""

  [[ -n "$project_name" ]] && frontmatter="$frontmatter
project: \"$project_name\""
  [[ -n "$branch_name" ]] && frontmatter="$frontmatter
branch: \"$branch_name\""

  frontmatter="$frontmatter
tags:"
  while IFS= read -r tag; do
    [[ -n "$tag" ]] && frontmatter="$frontmatter
  - $tag"
  done <<< "$(get_tags "$config_file")"
  frontmatter="$frontmatter
---"

  # Extract body (remove existing frontmatter)
  local body
  if [[ "$has_frontmatter" == "true" ]]; then
    body=$(printf '%s\n' "$content" | awk '
      BEGIN { in_fm=0; found_end=0 }
      /^---$/ { if (in_fm==0) { in_fm=1; next } else { found_end=1; next } }
      found_end==1 { print }
    ')
  else
    body="$content"
  fi

  # Write to destination
  local filename
  filename=$(basename "$expanded_path")
  local dest_path="$dest_folder/$filename"
  printf '%s\n\n%s\n' "$frontmatter" "$body" > "$dest_path" 2>/dev/null || {
    echo "Error: Could not write to: $dest_path" >&2
    return 1
  }

  # Open in Obsidian if requested
  if [[ "$open_after" == "true" ]]; then
    local uri
    uri=$(build_obsidian_uri "$vault_path" "$plans_folder/$filename")
    open_uri "$uri"
  fi

  echo "$dest_path"
  return 0
}
