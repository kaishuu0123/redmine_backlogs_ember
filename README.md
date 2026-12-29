REDMINE BACKLOGS EMBER
----------------------

A Redmine plugin for agile teams, for Redmine 6.1, 7.0 and RedMica 4.2.

It is a largely rewritten fork of [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs).
The name comes from the embers still glowing in a backlog, the large log at the back of a fire.

TESTED VERSIONS
---------------

As of 2026-12-28, with Ruby 3.4.13 (Rails 7.2.4 on Redmine 6.1, Rails 8.1.4.1 on the others).

| Application | SQLite 3.46 | MySQL 8.4.13 | PostgreSQL 17.12 |
|---|---|---|---|
| Redmine 7.0.4 | tests | tests, real data upgrade | tests |
| Redmine 6.1.7 | tests, upgrade check, browser tests | tests, upgrade check | tests, upgrade check |
| RedMica 4.2.2 | tests, upgrade check, browser tests | tests, upgrade check | tests, upgrade check |

- tests: Ruby functional tests (58)
- upgrade check: upgrading test data in the old redmine_backlogs schema (migration 049)
- real data upgrade: a copy of a real Redmine 2.6.10 database (MariaDB 10.5.12)
- browser tests: Playwright (2 scenarios, Chromium)

Running Redmine 7.0 on **MariaDB has not been tested**. Redmine 6.0 and earlier are not supported.

INSTALLATION
------------

The directory name must be `redmine_backlogs_ember`. Run in the Redmine root:

    git clone <repository URL> plugins/redmine_backlogs_ember
    bundle install
    bin/rails redmine:plugins:migrate RAILS_ENV=production
    bin/rails assets:precompile RAILS_ENV=production   # as your Redmine setup requires

Restart Redmine. If you used redmine_backlogs before, read [UPGRADE.md](UPGRADE.md) first.

### Setup

Do these before you start using it. Without them the Backlogs menu does not appear or items cannot be created.

1. Administration > Enumerations: make sure one issue priority is the default.
2. Administration > Trackers: create the trackers for stories and tasks (for example Story and Task),
   with a default status, and set up their workflow for your roles. Without a workflow, statuses cannot be
   changed (cards on the task board cannot be moved). "Copy workflow from" on the new tracker form is the quick way.
3. Administration > Plugins > Configure: choose the story trackers and the task tracker.
   The task tracker must not be one of the story trackers.
4. Administration > Roles and permissions: grant the Backlogs permissions.
5. In each project, under Settings: enable the Backlogs module, and enable the story and task
   trackers for the project.

SCREENSHOTS
-----------

### Backlogs

![Backlogs](screenshots/backlogs.png)

### Task board

![Task board](screenshots/taskboard.png)

### Release

![Release](screenshots/release.png)

AUTHORS
-------
Redmine Backlogs Ember is developed by kaishuu0123.
Please send questions and bug reports to this repository. The authors of the original Redmine Backlogs
are not involved in Ember, so please do not contact them about it.

It is based on [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs), written by
friflaj (Emiliano Heyns), Mark Maglana, John Yani, mikoto20000, Frank Blendinger, Bo Hansen, stevel, Patrick Atamaniuk and many other contributors.
See [CREDITS.txt](CREDITS.txt).

LICENSE
-------
This plugin is released under the GPL v2 license. See
LICENSE.txt for more information.


日本語の説明と、作り直した画面で落ちている機能の一覧は [README_ja.md](README_ja.md) にあります。
