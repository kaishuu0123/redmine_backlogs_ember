# Redmine Backlogs Ember

A Redmine plugin for agile teams, for Redmine 6.1, 7.0 and RedMica 4.2.

It is a largely rewritten fork of the [maedadev version](https://github.com/maedadev/redmine_backlogs) of [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs) ([history](#history)).
The name comes from the embers still glowing in a backlog, the large log at the back of a fire.

日本語: [README_ja.md](README_ja.md)

## Features

- Backlog: order stories by drag and drop, plan sprints, edit in place
- Task board: add tasks, move them between statuses, log time
- Story points, and velocity on the roadmap

## Screenshots

### Backlog

![Backlog](screenshots/backlogs.png)

### Task board

![Task board](screenshots/taskboard.png)

## Requirements

- Redmine 6.1 or later
  - 6.1
  - 7.0
- RedMica 4.2
- Ruby 3.2 or later (RedMica 4.2 needs 3.3 or later)
- MySQL, MariaDB, PostgreSQL or SQLite

See [tested versions](docs/development.md#tested-versions) for the versions and combinations that have been tested.

Node.js is not needed to run it: the built JavaScript and CSS are in the repository.

## Installation

If you used redmine_backlogs before, read the [upgrade guide](docs/upgrade.md) instead.

The directory name must be `redmine_backlogs_ember`. Run in the Redmine root:

    git clone https://github.com/kaishuu0123/redmine_backlogs_ember.git plugins/redmine_backlogs_ember
    bundle install
    bin/rails redmine:plugins:migrate RAILS_ENV=production
    bin/rails assets:precompile RAILS_ENV=production   # as your Redmine setup requires

Restart Redmine.

### Setup after installation

After restarting Redmine, do these before you start using it. Without them the Backlogs menu does not appear or items cannot be created.

1. Administration > Enumerations: make sure one issue priority is the default.
2. Administration > Trackers: create the trackers for stories and tasks (for example Story and Task),
   with a default status, and set up their workflow for your roles. Without a workflow, statuses cannot be
   changed (cards on the task board cannot be moved). "Copy workflow from" on the new tracker form is the quick way.
3. Administration > Plugins > Configure: choose the story trackers and the task tracker.
   The task tracker must not be one of the story trackers.
4. Administration > Roles and permissions: grant the Backlogs permissions.
5. In each project, under Settings: enable the Backlogs module, and enable the story and task
   trackers for the project.

## Documentation

- [Upgrading from redmine_backlogs](docs/upgrade.md)
- [Features removed in the rewrite](docs/removed-features.md)
- [Development, tests and tested versions](docs/development.md)

## History

1. [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs): the original. Its history goes back to commits by Mark Maglana in 2009.
2. [maedadev/redmine_backlogs](https://github.com/maedadev/redmine_backlogs): a fork of it, which continued with support for Redmine 4.1, 5 and Rails 7.1.
3. Redmine Backlogs Ember: rewritten starting from the maedadev version.

The maedadev version was chosen as the base because it had gone further in supporting newer Redmine.
The history of this repository starts with the import of the maedadev version. For earlier history, see the repositories above.

## Authors

Redmine Backlogs Ember is developed by kaishuu0123.
Please send questions and bug reports to this repository. The authors of the original Redmine Backlogs
and of the maedadev version are not involved in Ember, so please do not contact them about it.

It is based on [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs), written by
friflaj (Emiliano Heyns), Mark Maglana, John Yani, mikoto20000, Frank Blendinger, Bo Hansen, stevel, Patrick Atamaniuk and many other contributors.
See [CREDITS.txt](CREDITS.txt).
The [maedadev version](https://github.com/maedadev/redmine_backlogs/graphs/contributors) was maintained by the contributors to that repository.

## License

GPL v2. See [LICENSE.txt](LICENSE.txt).
