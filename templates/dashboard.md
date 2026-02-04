# Claude Plans Dashboard

## Recent Plans
```dataview
TABLE
  created as "Created",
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
