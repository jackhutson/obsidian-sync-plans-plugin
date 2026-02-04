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
