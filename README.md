# obsidian-sync

A **Claude Code plugin** that syncs plan files to your Obsidian vault with YAML frontmatter for Dataview queries.

> **Note:** This is a plugin for [Claude Code](https://github.com/anthropics/claude-code), Anthropic's CLI tool. It is NOT an Obsidian community plugin.

## Features

- **Token Efficient**: Commands run as shell scripts, minimal LLM overhead
- **Flexible Sync Triggers**: Choose when to sync - on every write, task completion, session end, or manually
- **Custom Plan Paths**: Configure which directories to watch for plan files (supports Superpowers, custom setups)
- **Manual Sync**: Use `/obsidian-sync:sync` to sync the current plan or `--all` for all plans
- **Open in Obsidian**: Manual sync opens the note in Obsidian automatically
- **Interactive Configuration**: Use `/obsidian-sync:configure` to set up your vault path and preferences
- **Dataview Dashboards**: Install ready-to-use dashboard with `/obsidian-sync:install-dashboards`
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
- **Plan Paths**: Glob patterns for plan file locations (see below)
- **Tags**: YAML frontmatter tags (default: claude-code, plan, auto-synced)
- **Scope**: Project-specific or global configuration

### Configuration File

Settings are stored in `.claude/obsidian-sync.local.md` with YAML frontmatter:

```yaml
---
vault_path: /path/to/obsidian/vault
plans_folder: Claude Plans
enabled: true
sync_trigger: on_write
plan_paths:
  - ~/.claude/plans/*.md
  - .claude/plans/*.md
tags:
  - claude-code
  - plan
  - auto-synced
---
```

### Sync Triggers

Control when plans are synced with the `sync_trigger` option:

| Trigger | Description |
|---------|-------------|
| `on_write` | Sync immediately when a plan file is written (default) |
| `on_task_complete` | Sync all plans when a task is marked completed |
| `on_session_end` | Sync all plans when the Claude Code session ends |
| `manual` | Only sync via `/obsidian-sync:sync` command |

Example for minimal interruption (sync only at session end):

```yaml
sync_trigger: on_session_end
```

### Custom Plan Paths

By default, the plugin syncs plans from:
- `~/.claude/plans/*.md` - Global Claude Code plans directory
- `.claude/plans/*.md` - Project-local plans directory

You can add custom paths for tools that store plans elsewhere. For example, if you use Superpowers which stores plans in `docs/plans/`:

```yaml
plan_paths:
  - ~/.claude/plans/*.md
  - .claude/plans/*.md
  - docs/plans/*.md
```

Relative paths are resolved from the project root. Glob patterns support `*` wildcards.

Configuration is checked in this order:
1. `$PWD/.claude/obsidian-sync.local.md` (project-specific)
2. `~/.claude/obsidian-sync.local.md` (global)

## Commands

| Command | Description |
|---------|-------------|
| `/obsidian-sync:configure` | Interactive setup wizard |
| `/obsidian-sync:sync` | Sync latest plan, open in Obsidian |
| `/obsidian-sync:sync --all` | Sync all plans |
| `/obsidian-sync:sync --no-open` | Sync without opening Obsidian |
| `/obsidian-sync:install-dashboards` | Install Dataview dashboard template |

## Usage

### Automatic Sync

Once configured, plans are automatically synced based on your `sync_trigger` setting:
- **on_write**: Synced automatically when plan files are written
- **on_task_complete**: Synced when tasks are marked completed
- **on_session_end**: Synced when the Claude Code session ends
- **manual**: Only synced via manual commands

### Manual Sync

Sync the current session's plan (opens in Obsidian by default):
```
/obsidian-sync:sync
```

Sync all plans from configured paths:
```
/obsidian-sync:sync --all
```

Sync without opening Obsidian:
```
/obsidian-sync:sync --no-open
```

### Dataview Dashboard

Install a ready-to-use dashboard for viewing your synced plans:
```
/obsidian-sync:install-dashboards
```

This creates `_Dashboard.md` in your plans folder with queries for:
- Recent plans (last 10)
- Plans by project
- Today's plans
- This week's plans

Requires the [Dataview](https://github.com/blacksmithgu/obsidian-dataview) plugin in Obsidian.

## Synced File Format

Each synced plan includes YAML frontmatter:

```yaml
---
created: 2024-01-15T10:30:00Z
source: ~/.claude/plans/session-abc123.md
synced: 2024-01-15T14:45:00Z
working_dir: ~/projects/my-app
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
