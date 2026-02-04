---
description: Manually sync Claude Code plans to Obsidian vault
argument-hint: "[--all]"
allowed-tools: ["Read", "Bash", "Write"]
---

# Obsidian Sync Command

Manually sync plan files to the configured Obsidian vault.

## Arguments

- No arguments: Sync the current session's plan file (if exists)
- `--all`: Sync all plans from all configured plan_paths

## Behavior

1. Read config from `.claude/obsidian-sync.local.md` (check project directory first, then ~/.claude/)
2. If no config found, prompt user to run `/obsidian-sync:configure` first
3. Validate the vault path exists
4. For single sync: Find current plan file, sync it with YAML frontmatter
5. For `--all`: Iterate all .md files matching configured `plan_paths` patterns (default: ~/.claude/plans/*.md, .claude/plans/*.md)
6. Report results (X plans synced, Y skipped, Z errors)

## Config Location

The plugin looks for configuration in this order:
1. `$PWD/.claude/obsidian-sync.local.md` (project-specific)
2. `~/.claude/obsidian-sync.local.md` (global)

## Sync Logic

For each plan file:
1. Read the plan content
2. Generate or preserve YAML frontmatter with:
   - `created`: Original creation timestamp (preserved if exists)
   - `source`: Original file path
   - `synced`: Current sync timestamp
   - `working_dir`: Working directory when synced
   - `project`: Git project name (if in a git repo)
   - `branch`: Git branch name (if in a git repo)
   - `tags`: Configured tags (default: claude-code, plan, auto-synced)
3. Write to `{vault_path}/{plans_folder}/{filename}.md`

## Implementation Notes

- Use the same sync logic as the PostToolUse hook script
- The script is located at `${CLAUDE_PLUGIN_ROOT}/hooks/scripts/plan-sync.sh`
- For manual invocation, read the config and iterate over plan files
- Report success/failure for each file synced
