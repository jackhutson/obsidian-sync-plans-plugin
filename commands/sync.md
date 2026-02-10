---
description: Manually sync Claude Code plans to Obsidian vault
argument-hint: "[--all] [--no-open] [--dry-run]"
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
- `--dry-run`: Show what would sync without writing

Report the result to the user.
