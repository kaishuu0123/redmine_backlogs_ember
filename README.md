REDMINE BACKLOGS EMBER
----------------------

A Redmine plugin for agile teams, for Redmine 7.0 / RedMica 4.2.

It is a largely rewritten fork of [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs).
The name comes from the embers still glowing in a backlog, the large log at the back of a fire.

INSTALLATION
------------

The directory name must be `redmine_backlogs_ember`:

    git clone <repository URL> plugins/redmine_backlogs_ember
    bundle install
    bin/rails redmine:plugins:migrate RAILS_ENV=production

If you used redmine_backlogs before, remove `plugins/redmine_backlogs`, back up the database
and run this before the migration (see [UPGRADE_ja.md](UPGRADE_ja.md)):

    bin/rails redmine:backlogs:take_over RAILS_ENV=production

SCREENSHOTS
-----------

### Backlogs

![Backlogs](screenshots/backlogs.png)

### Task board

![Task board](screenshots/taskboard.png)

### Release

![Release](screenshots/release.png)

PROJECT HEALTH
--------------

[![Build Status](https://secure.travis-ci.org/backlogs/redmine_backlogs.png?branch=master)](http://travis-ci.org/backlogs/redmine_backlogs)
[![Code Climate](https://codeclimate.com/github/backlogs/redmine_backlogs.png)](https://codeclimate.com/github/backlogs/redmine_backlogs)
[![Dependency Status](https://gemnasium.com/backlogs/redmine_backlogs.png)](https://gemnasium.com/backlogs/redmine_backlogs)


LICENSE
-------
This plugin is released under the GPL v2 license. See
LICENSE for more information.

Due to time restraints I can only support the latest release, PLEASE take this into consideration before posting issues. Upgrade first.


日本語の説明と、作り直した画面で落ちている機能の一覧は [README_ja.md](README_ja.md) にあります。
