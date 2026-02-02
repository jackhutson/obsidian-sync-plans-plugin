---
vault_path: /Users/yourname/Documents/Obsidian/MyVault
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
- **Plans Folder**: Subfolder where synced plans are stored (created automatically)
- **Enabled**: Whether automatic sync on plan file writes is active
- **Tags**: YAML frontmatter tags added to each synced file for Dataview queries

## Location

This file can be placed in two locations:
- `$PROJECT/.claude/obsidian-sync.local.md` - Project-specific configuration
- `~/.claude/obsidian-sync.local.md` - Global configuration (fallback)

Project-specific configuration takes precedence over global configuration.

## Usage

Once configured, plans are automatically synced to your Obsidian vault when:
- You write to a plan file during plan mode
- You run `/obsidian-sync:sync` manually
- You run `/obsidian-sync:sync --all` to sync all plans

## Dataview Queries

Example Dataview queries for your Obsidian vault:

```dataview
TABLE created, project, branch
FROM #claude-code
SORT created DESC
```

```dataview
LIST
FROM #plan
WHERE project = "my-project"
SORT synced DESC
```
