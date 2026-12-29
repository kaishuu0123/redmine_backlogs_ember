# Upgrading from redmine_backlogs

For Redmine 6.1, 7.0 / RedMica 4.2 on MySQL, MariaDB or PostgreSQL. See [tested versions](development.md#tested-versions).

日本語: [upgrade_ja.md](upgrade_ja.md)

## Main changes

- The master backlog and task board have been rewritten in React and TypeScript. They do not depend on Redmine's own JavaScript.
- Burndown charts and their XML / CSV downloads have been removed. Velocity is the only metric.
  - Migration 052 drops the daily history tables (`rb_issue_history`, `rb_sprint_burndown`). You need a database backup to get them back.
  - The "velocity based on remaining hours" line on issues has been removed.
- Releases (the release pages, release multiview and the release fields on issues) have been removed. The tables and `issues.release_id` are kept. A saved query that filtered by release still filters by it without showing the condition, so recreate it.
- Backlogs sharing (subproject stories in the backlog, sprints shared across projects) has been removed. Each project’s backlog and task board show only that project’s stories. If you used sharing, what you see will change. No data is deleted. The "Show project name in backlogs" setting is gone too.
- Other tables and data that are no longer used are kept.
- Built JS / CSS is included in `assets/`, so Node.js is not needed in production.

## The plugin ID

The plugin ID changed from `redmine_backlogs` to `redmine_backlogs_ember`. The records under the old ID (which migrations have run, and the settings) are taken over by `redmine:backlogs:take_over`, described below.

Prerequisite: the old plugin's migrations have been applied up to 049. Check on the source database:

    select version from schema_migrations where version like '%-redmine_backlogs';

If `49-redmine_backlogs` is missing, update the old plugin to 049 first. Upgrading directly from a schema older than 049 has not been tested.

Real data from Redmine 2.6.10 (MariaDB 10.5) has been migrated to Redmine 7.0 on MySQL 8.4 and on MariaDB 10.5.

### What take_over does

Redmine records which plugin migrations have run together with the plugin ID (such as `49-redmine_backlogs`), and stores the settings as `plugin_redmine_backlogs`. With the new ID and nothing else, Redmine would treat the plugin as never installed and run every migration again. `redmine:backlogs:take_over` renames these records and the settings to the new ID. It does not change issues or other data. It does nothing when there is nothing to take over, so it is safe to run more than once.

### Steps

1. Back up the database and the attachment files. Work on a copy from here on.
2. Set up Redmine 6.1 or 7.0 and restore the database following Redmine's own instructions. On MySQL / MariaDB, also check the [isolation level](#transaction-isolation-level-mysql--mariadb) in `config/database.yml`. Whether Redmine's own migrations from your old version succeed has to be checked separately from this plugin.
3. On MySQL / MariaDB, if the character set is `utf8` (`utf8mb3`), convert it to `utf8mb4` now ([character set](#character-set-mysql--mariadb)), before Redmine's `db:migrate`.
4. Check for tables of old plugins whose names clash with tables of Redmine itself ([table name clashes](#table-name-clashes)).
5. Remove the old `plugins/redmine_backlogs` and put this plugin in `plugins/redmine_backlogs_ember` (the directory name is fixed). The two cannot be installed together; while the old one is there, startup and `bundle install` stop with a message saying so. `take_over` does not need the old plugin files (it only reads the records in the database).
6. Run:

       bundle install
       bin/rails db:migrate RAILS_ENV=production
       bin/rails redmine:backlogs:take_over RAILS_ENV=production
       bin/rails redmine:plugins:migrate RAILS_ENV=production
       bin/rails assets:precompile RAILS_ENV=production   # as your Redmine setup requires

   If you forget `take_over`, `redmine:plugins:migrate` stops without changing anything and prints the command to run. After taking over you cannot go back to the old plugin (restore the database backup to do so).

   The migrations added by this plugin are 050 (widen the history column), 051 (default `issues.position` to 0) and 052 (drop the history tables).
7. Restart Redmine, then check and save the story / task trackers in Administration > Plugins > Configure.
8. Check the Backlogs permissions in Administration > Roles and permissions.
9. Verify the backlog order, sprint membership, story points and the velocity on the roadmap.

### Details of the steps

#### Table name clashes

If a table of an old plugin has the same name as a table of the new Redmine itself, `db:migrate` stops with `Table '...' already exists`. The case we found is the `webhooks` table of the `redmine_webhook` plugin (Redmine 7.0 has webhooks built in).

    show tables like 'webhooks';
    select * from webhooks;   -- note down the entries
    rename table webhooks to webhooks_redmine_webhook_plugin;

After the upgrade, register those entries again as Redmine webhooks. If it stops on another table, check its contents and rename it in the same way.

#### Character set (MySQL / MariaDB)

Tables in `utf8` (`utf8mb3`) cannot store 4-byte characters such as emoji, and saving them fails. Convert to `utf8mb4` as part of the upgrade.

    -- current state (replace redmine below with your database name)
    select table_collation, count(*) from information_schema.tables where table_schema = 'redmine' group by 1;

    -- generate the conversion statements, then run the output
    select concat('alter table `', table_name, '` convert to character set utf8mb4 collate utf8mb4_general_ci;')
      from information_schema.tables where table_schema = 'redmine' and table_type = 'BASE TABLE';
    alter database redmine character set utf8mb4 collate utf8mb4_general_ci;

Also set `encoding: utf8mb4` in `config/database.yml`. If the connection stays on `utf8`, saving still fails after the conversion.

#### Transaction isolation level (MySQL / MariaDB)

Redmine recommends `READ COMMITTED`. The variable name used in `config/database.yml.example`, `transaction_isolation`,
is not accepted by MariaDB 10.5 and the connection fails. Use `tx_isolation` on MariaDB 10.5.

    production:
      adapter: mysql2
      # ...
      encoding: utf8mb4
      variables:
        tx_isolation: "READ-COMMITTED"          # MariaDB 10.5
        # transaction_isolation: "READ-COMMITTED"   # MySQL
