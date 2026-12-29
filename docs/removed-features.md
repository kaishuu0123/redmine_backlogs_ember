# Features removed in the rewrite

Compared with the code before the rewrite (`6e2e5cf9`).

日本語: [removed-features_ja.md](removed-features_ja.md)

## Candidates to bring back (not planned for now)

- [ ] Task board: editing the priority of a task
- [ ] Task board: filtering by priority
- [ ] Task board: the project name on a story card of another project
- [ ] Print styles for the backlog and the task board

## Also not there

- Task board: total estimated hours of the sprint
- Backlog: estimated hours on story rows and sprints
- Backlog: points by tracker
- Backlog: XML download of a sprint
- Burndown and other charts, and their settings (velocity is kept)
- Shift+click on an issue number to open it in the same tab

## Removed on purpose

- Releases: the release list and pages, release multiview, releases in the backlog, the release and its
  relationship on issues, setting it from the context menu and bulk edit, and "Release" in the issue list and
  the spent time report. The data in the tables and columns is kept.
- Sprint reset (put statuses and creation dates back to the start of the sprint and delete the history), and its permission
- Impediments, screens and API. Existing ones remain as ordinary issues.
- Setting the start and due dates of a story from its sprint
- Assigning a task to whoever changes its status
- Scrum statistics screen, menu and scoring (velocity is shown in the roadmap sidebar)
- Moving the story status along with the average progress of its tasks (where still set, the story is closed when all tasks are)
- Sprint wiki pages (links and template settings). Existing pages remain in the Redmine wiki.
- The assignee on story cards of the task board (the issue can still have one)
- Sorting task board stories by subject (the backlog order is used)
- "Velocity based on remaining hours" and the daily history (velocity is calculated from closed stories)
- Backlogs sharing (subproject stories, sprints shared across projects)
- PDF cards, with their label stock and print order settings
