# Plans MOC

> [!info] Requires the [Dataview](https://github.com/blacksmithgu/obsidian-dataview) community plugin.

## Recent Plans
```dataview
TABLE
  dateformat(created, "yyyy-MM-dd HH:mm") as "Created",
  project as "Project",
  branch as "Branch",
  synced as "Synced"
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
WHERE created >= date(today) AND created < date(today) + dur(1 day)
SORT created DESC
```

## This Week
```dataview
TABLE dateformat(created, "yyyy-MM-dd HH:mm") as "Created", project as "Project"
FROM #claude-code
WHERE date(created) >= date(today) - dur(7 days)
SORT created DESC
```
