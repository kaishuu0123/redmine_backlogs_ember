# Features removed in the rewrite

Features that are gone compared with [`6e2e5cf9`](https://github.com/maedadev/redmine_backlogs/commit/6e2e5cf988f36e32dc69ebf0a161dd2e9e5886a7) of [maedadev/redmine_backlogs](https://github.com/maedadev/redmine_backlogs), which the rewrite started from.

日本語: [removed-features_ja.md](removed-features_ja.md)

## Backlog

- Releases (the release list and pages, release multiview, releases in the backlog). The data in the tables is kept.
- Backlogs sharing (subproject stories, sprints shared across projects)
- Sprint reset (put statuses and creation dates back to the start of the sprint and delete the history), and its permission
- Estimated hours on story rows and sprints
- Points by tracker
- XML download of a sprint
- Print styles and PDF cards, with their label stock and print order settings
- Sprint wiki pages (links and template settings). Existing pages remain in the Redmine wiki.

## Task board

- Editing the priority of a task, and filtering by priority
- Total estimated hours of the sprint
- The assignee on story cards (the issue can still have one)
- The project name on a story card of another project
- Sorting stories by subject (the backlog order is used)
- Assigning a task to whoever changes its status
- Print styles

## Charts and statistics

- Burndown and other charts, and their settings
- Scrum statistics screen, menu and scoring (velocity is shown in the roadmap sidebar)
- "Velocity based on remaining hours" on issues and the daily history (velocity is calculated from closed stories)

## Issues

- The release and release relationship fields, setting them from the context menu and bulk edit, and "Release" in the issue list and the spent time report
- Impediments, screens and API. Existing ones remain as ordinary issues.
- Setting the start and due dates of a story from its sprint
- Moving the story status along with the average progress of its tasks (where still set, the story is closed when all tasks are)
- Shift+click on an issue number to open it in the same tab
