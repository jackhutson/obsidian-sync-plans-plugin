# Obsidian Sync Token Efficiency MVP

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Reduce token consumption by moving LLM-interpreted commands to deterministic shell scripts, add Dataview dashboard templates, and enable "open in Obsidian" on manual sync.

**Architecture:** Replace markdown command files with shell scripts that use `read` prompts for user input. Commands remain as thin wrappers that invoke scripts. Dashboard templates are installed via a dedicated script.

**Tech Stack:** Bash, YAML parsing (sed/awk), Obsidian URI scheme (`obsidian://open`)

---

## Task 1: Create Shared Library Script

Extract common functions (YAML parsing, config loading, sync logic) into a shared library to eliminate duplication across hook scripts.

**Files:**
- Create: `hooks/scripts/lib/common.sh`
- Modify: `hooks/scripts/plan-sync.sh`
- Modify: `hooks/scripts/task-complete-sync.sh`
- Modify: `hooks/scripts/session-end-sync.sh`

**Step 1: Create the shared library**

```bash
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
    echo "~/.claude/plans/*.md"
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
    local regex_pattern=$(echo "$expanded_pattern" | sed 's/\./\\./g; s/\*/.*/g')
    if [[ "$expanded_file" =~ ^${regex_pattern}$ ]]; then
      return 0
    fi
  done <<< "$plan_paths"
  return 1
}

# Sync a single plan file to vault
# Args: source_file config_file [open_after]
sync_plan_file() {
  local source_file="$1"
  local config_file="$2"
  local open_after="${3:-false}"

  local expanded_path="${source_file/#\~/$HOME}"

  # Get config values
  local vault_path=$(get_config "vault_path" "" "$config_file")
  vault_path="${vault_path/#\~/$HOME}"
  local plans_folder=$(get_config "plans_folder" "Claude Plans" "$config_file")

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
  local content=$(cat "$expanded_path")
  local synced_time=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

  # Check for existing frontmatter
  local has_frontmatter=false
  local created_time=""
  if [[ "$content" =~ ^---($|[[:space:]]) ]]; then
    has_frontmatter=true
    created_time=$(echo "$content" | sed -n '/^---$/,/^---$/p' | grep '^created:' | sed 's/created: *//' | head -1)
  fi
  created_time="${created_time:-$synced_time}"

  # Get git info
  local project_name="" branch_name=""
  if git_root=$(git rev-parse --show-toplevel 2>/dev/null); then
    project_name=$(basename "$git_root")
    branch_name=$(git branch --show-current 2>/dev/null || echo "")
  fi

  # Build frontmatter
  local frontmatter="---
created: $created_time
source: $source_file
synced: $synced_time
working_dir: $PWD"

  [[ -n "$project_name" ]] && frontmatter="$frontmatter
project: $project_name"
  [[ -n "$branch_name" ]] && frontmatter="$frontmatter
branch: $branch_name"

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
    body=$(echo "$content" | awk '
      BEGIN { in_fm=0; found_end=0 }
      /^---$/ { if (in_fm==0) { in_fm=1; next } else { found_end=1; next } }
      found_end==1 { print }
    ')
  else
    body="$content"
  fi

  # Write to destination
  local filename=$(basename "$expanded_path")
  local dest_path="$dest_folder/$filename"
  echo "$frontmatter

$body" > "$dest_path" 2>/dev/null || {
    echo "Error: Could not write to: $dest_path" >&2
    return 1
  }

  # Open in Obsidian if requested
  if [[ "$open_after" == "true" ]]; then
    local vault_name=$(basename "$vault_path")
    local encoded_file=$(printf '%s' "$plans_folder/$filename" | sed 's/ /%20/g')
    open "obsidian://open?vault=$vault_name&file=$encoded_file" 2>/dev/null || true
  fi

  echo "$dest_path"
  return 0
}
```

**Step 2: Create the lib directory and write the file**

Run: `mkdir -p hooks/scripts/lib && cat > hooks/scripts/lib/common.sh << 'SCRIPT' ... SCRIPT`

**Step 3: Make executable**

Run: `chmod +x hooks/scripts/lib/common.sh`

**Step 4: Commit**

```bash
git add hooks/scripts/lib/common.sh
git commit -m "feat: add shared library for obsidian-sync scripts

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```

---

## Task 2: Refactor plan-sync.sh to Use Shared Library

Simplify the main hook script by using the shared library.

**Files:**
- Modify: `hooks/scripts/plan-sync.sh`

**Step 1: Update plan-sync.sh**

Replace the entire file with:

```bash
#!/bin/bash
# Obsidian Plan Sync Hook - triggered on Write tool use

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

TRIGGER_TYPE="${1:-on_write}"
HOOK_INPUT=$(cat)

# Fast early exit
if [[ ! "$HOOK_INPUT" == *"plans"* ]] && [[ ! "$HOOK_INPUT" == *".claude"* ]]; then
  exit 0
fi

# Check jq
command -v jq &>/dev/null || exit 0

# Extract file path
FILE_PATH=$(echo "$HOOK_INPUT" | jq -r '.tool_input.file_path // empty')
[[ -z "$FILE_PATH" ]] && exit 0

# Load config
CONFIG_FILE=$(find_config) || exit 0

# Check enabled
[[ "$(get_config enabled true "$CONFIG_FILE")" == "false" ]] && exit 0

# Check trigger matches
SYNC_TRIGGER=$(get_config sync_trigger on_write "$CONFIG_FILE")
[[ "$SYNC_TRIGGER" != "$TRIGGER_TYPE" ]] && exit 0

# Check path matches
PLAN_PATHS=$(get_plan_paths "$CONFIG_FILE")
matches_plan_path "$FILE_PATH" "$PLAN_PATHS" || exit 0

# Sync (no open for automatic hooks)
DEST=$(sync_plan_file "$FILE_PATH" "$CONFIG_FILE" false) || exit 0

# Output JSON
jq -n --arg synced "$DEST" '{"hookSpecificOutput": {"synced": $synced}}'
```

**Step 2: Test the hook**

Run: `echo '{"tool_input":{"file_path":"~/.claude/plans/test.md"}}' | bash hooks/scripts/plan-sync.sh on_write`
Expected: Silent exit (no config) or JSON output (with config)

**Step 3: Commit**

```bash
git add hooks/scripts/plan-sync.sh
git commit -m "refactor: simplify plan-sync.sh using shared library

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```

---

## Task 3: Refactor Other Hook Scripts

Update task-complete-sync.sh and session-end-sync.sh to use shared library.

**Files:**
- Modify: `hooks/scripts/task-complete-sync.sh`
- Modify: `hooks/scripts/session-end-sync.sh`

**Step 1: Update task-complete-sync.sh**

```bash
#!/bin/bash
# Obsidian Plan Sync - Task Complete Trigger

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

HOOK_INPUT=$(cat)
command -v jq &>/dev/null || exit 0

# Only trigger on status=completed
STATUS=$(echo "$HOOK_INPUT" | jq -r '.tool_input.status // empty')
[[ "$STATUS" != "completed" ]] && exit 0

CONFIG_FILE=$(find_config) || exit 0
[[ "$(get_config enabled true "$CONFIG_FILE")" == "false" ]] && exit 0
[[ "$(get_config sync_trigger on_write "$CONFIG_FILE")" != "on_task_complete" ]] && exit 0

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

[[ $SYNCED -gt 0 ]] && jq -n --argjson count "$SYNCED" '{"hookSpecificOutput": {"synced_on_task_complete": $count}}'
exit 0
```

**Step 2: Update session-end-sync.sh**

```bash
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
```

**Step 3: Commit**

```bash
git add hooks/scripts/task-complete-sync.sh hooks/scripts/session-end-sync.sh
git commit -m "refactor: update hook scripts to use shared library

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```

---

## Task 4: Create Shell-Based Configure Script

Replace the LLM-interpreted configure.md with an interactive shell script.

**Files:**
- Create: `hooks/scripts/configure.sh`
- Modify: `commands/configure.md` (make it a thin wrapper)

**Step 1: Create configure.sh**

```bash
#!/bin/bash
# Interactive configuration for obsidian-sync plugin

set -e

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

# Helper to parse existing config
parse_value() {
  local key="$1" file="$2"
  sed -n '/^---$/,/^---$/p' "$file" 2>/dev/null | grep "^${key}:" | sed "s/^${key}: *//" | head -1 | tr -d '"'"'"
}

# Load defaults from existing config
if [[ -n "$EXISTING_CONFIG" ]]; then
  DEFAULT_VAULT=$(parse_value "vault_path" "$EXISTING_CONFIG")
  DEFAULT_FOLDER=$(parse_value "plans_folder" "$EXISTING_CONFIG")
  DEFAULT_TRIGGER=$(parse_value "sync_trigger" "$EXISTING_CONFIG")
  DEFAULT_ENABLED=$(parse_value "enabled" "$EXISTING_CONFIG")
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
cat > "$CONFIG_PATH" << EOF
---
vault_path: $DISPLAY_VAULT
plans_folder: $PLANS_FOLDER
enabled: true
sync_trigger: $SYNC_TRIGGER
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

echo ""
echo "Configuration saved to: $CONFIG_PATH"
echo ""
echo "To sync plans manually: /obsidian-sync:sync"
echo "To sync all plans: /obsidian-sync:sync --all"
```

**Step 2: Make executable**

Run: `chmod +x hooks/scripts/configure.sh`

**Step 3: Update commands/configure.md to invoke script**

```markdown
---
description: Configure Obsidian vault path and sync settings interactively
allowed-tools: ["Bash"]
---

# Obsidian Configure

Run the interactive configuration script:

```bash
bash ${CLAUDE_PLUGIN_ROOT}/hooks/scripts/configure.sh
```

Report the result to the user.
```

**Step 4: Commit**

```bash
git add hooks/scripts/configure.sh commands/configure.md
git commit -m "feat: replace configure command with interactive shell script

Reduces token consumption by ~80% - no LLM interpretation needed.

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```

---

## Task 5: Create Shell-Based Sync Script

Replace LLM-interpreted sync.md with a shell script that handles both single and --all modes.

**Files:**
- Create: `hooks/scripts/sync.sh`
- Modify: `commands/sync.md`

**Step 1: Create sync.sh**

```bash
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
```

**Step 2: Make executable**

Run: `chmod +x hooks/scripts/sync.sh`

**Step 3: Update commands/sync.md**

```markdown
---
description: Manually sync Claude Code plans to Obsidian vault
argument-hint: "[--all] [--no-open]"
allowed-tools: ["Bash"]
---

# Obsidian Sync

Run the sync script with provided arguments:

```bash
bash ${CLAUDE_PLUGIN_ROOT}/hooks/scripts/sync.sh $ARGS
```

Arguments:
- No args: Sync most recent plan, open in Obsidian
- `--all`: Sync all plans from configured paths
- `--no-open`: Don't open Obsidian after sync

Report the result to the user.
```

**Step 4: Commit**

```bash
git add hooks/scripts/sync.sh commands/sync.md
git commit -m "feat: replace sync command with shell script

Adds --no-open flag. Opens synced note in Obsidian by default.

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```

---

## Task 6: Create Dashboard Template Script

Create a script that installs Dataview dashboard templates to the user's vault.

**Files:**
- Create: `hooks/scripts/install-dashboards.sh`
- Create: `templates/dashboard.md`
- Create: `commands/install-dashboards.md`

**Step 1: Create dashboard template**

```markdown
# Claude Plans Dashboard

## Recent Plans
```dataview
TABLE
  created as "Created",
  project as "Project",
  branch as "Branch",
  sync_trigger as "Trigger"
FROM #claude-code
SORT created DESC
LIMIT 10
```

## Plans by Project
```dataview
TABLE length(rows) as "Count"
FROM #claude-code
GROUP BY project
SORT length(rows) DESC
```

## Today's Plans
```dataview
LIST
FROM #claude-code
WHERE date(created) = date(today)
SORT created DESC
```

## This Week
```dataview
TABLE created, project
FROM #claude-code
WHERE created >= date(today) - dur(7 days)
SORT created DESC
```
```

**Step 2: Create install script**

```bash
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
```

**Step 3: Make executable**

Run: `chmod +x hooks/scripts/install-dashboards.sh`

**Step 4: Create command wrapper**

```markdown
---
description: Install Dataview dashboard templates to your Obsidian vault
allowed-tools: ["Bash"]
---

# Install Dashboards

Run:

```bash
bash ${CLAUDE_PLUGIN_ROOT}/hooks/scripts/install-dashboards.sh
```

Report the result to the user.
```

**Step 5: Create templates directory and dashboard**

Run: `mkdir -p templates`

**Step 6: Commit**

```bash
git add templates/dashboard.md hooks/scripts/install-dashboards.sh commands/install-dashboards.md
git commit -m "feat: add Dataview dashboard template installer

Installs _Dashboard.md with recent plans, by-project, and weekly views.

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```

---

## Task 7: Update README and Documentation

Update documentation to reflect new shell-based commands.

**Files:**
- Modify: `README.md`

**Step 1: Update README**

Add to Features section:
```markdown
- **Token Efficient**: Commands run as shell scripts, minimal LLM overhead
- **Dataview Dashboards**: Install ready-to-use dashboard with `/obsidian-sync:install-dashboards`
- **Open in Obsidian**: Manual sync opens the note in Obsidian automatically
```

Add new section:
```markdown
## Commands

| Command | Description |
|---------|-------------|
| `/obsidian-sync:configure` | Interactive setup wizard |
| `/obsidian-sync:sync` | Sync latest plan, open in Obsidian |
| `/obsidian-sync:sync --all` | Sync all plans |
| `/obsidian-sync:install-dashboards` | Install Dataview dashboard template |
```

**Step 2: Commit**

```bash
git add README.md
git commit -m "docs: update README with new commands and features

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```

---

## Task 8: Final Testing and Cleanup

Verify all scripts work correctly.

**Step 1: Test configure script**

Run: `bash hooks/scripts/configure.sh`
Expected: Interactive prompts, config file created

**Step 2: Test sync script**

Run: `bash hooks/scripts/sync.sh`
Expected: Syncs latest plan or shows "no plans found"

Run: `bash hooks/scripts/sync.sh --all --no-open`
Expected: Syncs all plans without opening Obsidian

**Step 3: Test dashboard installer**

Run: `bash hooks/scripts/install-dashboards.sh`
Expected: Dashboard installed, opens in Obsidian

**Step 4: Final commit**

```bash
git add -A
git commit -m "chore: final cleanup for token efficiency MVP

Co-Authored-By: Claude Opus 4.5 <noreply@anthropic.com>"
```
