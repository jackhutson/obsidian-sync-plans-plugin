# Obsidian Sync Plugin

Sync Claude Code plan files to your Obsidian vault with YAML frontmatter for Dataview queries.

## Features

- **Automatic Sync**: Plans are synced to Obsidian when written during plan mode via PostToolUse hook
- **Manual Sync**: Use `/obsidian-sync:sync` to sync the current plan or `--all` for all plans
- **Interactive Configuration**: Use `/obsidian-sync:configure` to set up your vault path and preferences
- **Rich Frontmatter**: Adds metadata including timestamps, project info, git branch, and tags
- **Dataview Compatible**: Query your plans using Obsidian's Dataview plugin

## Installation

Install directly from GitHub:

```
/plugin https://github.com/jackhutson/obsidian-sync-plugin.git
```

Or if already added to a marketplace, enable with:

```
/plugin obsidian-sync
```

## Configuration

Run the configure command to set up your Obsidian vault:

```
/obsidian-sync:configure
```

This will prompt you for:
- **Vault Path**: Full path to your Obsidian vault directory
- **Plans Folder**: Subfolder name for synced plans (default: "Claude Plans")
- **Tags**: YAML frontmatter tags (default: claude-code, plan, auto-synced)
- **Scope**: Project-specific or global configuration

### Configuration File

Settings are stored in `.claude/obsidian-sync.local.md` with YAML frontmatter:

```yaml
---
vault_path: /path/to/obsidian/vault
plans_folder: Claude Plans
enabled: true
tags:
  - claude-code
  - plan
  - auto-synced
---
```

Configuration is checked in this order:
1. `$PWD/.claude/obsidian-sync.local.md` (project-specific)
2. `~/.claude/obsidian-sync.local.md` (global)

## Usage

### Automatic Sync

Once configured, plans are automatically synced whenever you write to a plan file during plan mode.

### Manual Sync

Sync the current session's plan:
```
/obsidian-sync:sync
```

Sync all plans from `~/.claude/plans/`:
```
/obsidian-sync:sync --all
```

## Synced File Format

Each synced plan includes YAML frontmatter:

```yaml
---
created: 2024-01-15T10:30:00Z
source: ~/.claude/plans/session-abc123.md
synced: 2024-01-15T14:45:00Z
working_dir: /Users/you/projects/my-app
project: my-app
branch: feature/new-feature
tags:
  - claude-code
  - plan
  - auto-synced
---

# Your Plan Content Here
```

## Dataview Queries

Use Obsidian's Dataview plugin to query your synced plans:

### List Recent Plans
```dataview
TABLE created, project, branch
FROM #claude-code
SORT created DESC
LIMIT 10
```

### Plans by Project
```dataview
LIST
FROM #plan
WHERE project = "my-project"
SORT synced DESC
```

### Plans from Today
```dataview
TABLE project, branch
FROM #claude-code
WHERE date(created) = date(today)
```

### Count Plans by Project
```dataview
TABLE length(rows) as "Plan Count"
FROM #claude-code
GROUP BY project
SORT length(rows) DESC
```

## Troubleshooting

### Plans Not Syncing Automatically

1. Check that the plugin is enabled: `/plugin obsidian-sync`
2. Verify configuration exists: Check for `.claude/obsidian-sync.local.md`
3. Ensure `enabled: true` in the config
4. Verify the vault path is correct and accessible

### Vault Path Not Found

Run `/obsidian-sync:configure` to update your vault path. The configure command will validate the path exists.

### Missing Frontmatter Fields

Some fields like `project` and `branch` only appear when syncing from within a git repository.

## License

MIT
