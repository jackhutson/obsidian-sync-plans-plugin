---
description: Configure Obsidian vault path and sync settings interactively
allowed-tools: ["Read", "Write", "Bash", "AskUserQuestion"]
---

# Obsidian Configure Command

Set up the Obsidian sync configuration interactively.

## Flow

1. Check if config exists at `.claude/obsidian-sync.local.md` (project) or `~/.claude/obsidian-sync.local.md` (global)
2. If exists, show current settings and ask if user wants to update
3. Prompt for settings using AskUserQuestion:
   - **Vault path** (required): Full path to Obsidian vault directory
   - **Plans folder name** (default: "Claude Plans"): Subfolder in vault for synced plans
   - **Tags** (default: claude-code, plan, auto-synced): Tags added to frontmatter
   - **Enable/disable sync**: Whether automatic sync is enabled
   - **Scope**: Project-specific or global configuration
4. Validate vault path exists (create if user confirms)
5. Write/update config file

## Configuration Scope

Ask the user where to save the configuration:
- **Project**: Save to `$PWD/.claude/obsidian-sync.local.md` - only affects this project
- **Global**: Save to `~/.claude/obsidian-sync.local.md` - affects all projects without project-specific config

## Config File Format

Write to the chosen location with this format:

```markdown
---
vault_path: /path/to/obsidian/vault
plans_folder: Claude Plans
enabled: true
tags:
  - claude-code
  - plan
  - auto-synced
---

# Obsidian Sync Configuration

This file configures the obsidian-sync plugin for Claude Code.

## Settings

- **Vault Path**: The root directory of your Obsidian vault
- **Plans Folder**: Subfolder where synced plans are stored
- **Enabled**: Whether automatic sync on plan file writes is active
- **Tags**: YAML frontmatter tags added to each synced file

## Usage

Plans are automatically synced when written during plan mode.
Use `/obsidian-sync:sync` to manually sync plans.
Use `/obsidian-sync:sync --all` to sync all existing plans.
```

## Validation

- Check that vault_path is a valid directory
- If vault doesn't exist, offer to create it or ask for a different path
- Ensure plans_folder name is valid (no path traversal characters)
