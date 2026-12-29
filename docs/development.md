# Development and tests

## Setting up a development environment

You need Ruby 3.2 or later, Git, and Node.js 22 (set in `mise.toml`; only for changing the screens).
SQLite is the easiest database for local work.

1. Get Redmine and link this repository into `plugins/`.

       git clone --branch 7.0-stable https://github.com/redmine/redmine.git
       git clone https://github.com/kaishuu0123/redmine_backlogs_ember.git redmine_backlogs_ember
       ln -s "$PWD/redmine_backlogs_ember" redmine/plugins/redmine_backlogs_ember
       cd redmine

2. Create `config/database.yml`.

       development:
         adapter: sqlite3
         database: db/development.sqlite3
       test:
         adapter: sqlite3
         database: db/test.sqlite3

3. Install the gems and create the database. Run this and the following commands in the Redmine root.

       bundle install
       bin/rails generate_secret_token
       bin/rails db:migrate redmine:plugins:migrate
       bin/rails redmine:load_default_data REDMINE_LANG=en

4. Start the server.

       bin/rails server

   Open http://127.0.0.1:3000 and log in as `admin` / `admin` (you are asked to change the password the first time).
   Then do the [setup after installation](../README.md#setup-after-installation).

### Demo data

To see the screens without doing the setup by hand, load the data used by the browser tests.
It configures the trackers and creates a demo project (`rb-e2e`).

    bin/rails runner plugins/redmine_backlogs_ember/frontend/e2e/seed.rb

It sets the admin password to `e2e-password`. Do not run it on a production or shared environment.

## Changing the screens (front end)

The screens are written in React and TypeScript. The source is in `frontend/`, the build output in `assets/`.
Run these in `frontend/` of this repository.

    npm ci
    npm run watch       # builds into assets/ on every change; reload the browser to see it
    npm test            # unit tests
    npm run typecheck   # type check

The build output is part of the repository. Run `npm run build` before committing and commit `assets/` too.

## Changing the server side

Ruby code is in `app/` and `lib/`, texts in `config/locales/`. Restart Redmine after changing `init.rb`
(permissions, menus, default settings).

## Tests

Run the Ruby tests in the Redmine root. Create the test database once first.

    rm -f db/schema.rb   # if left, the plugin migrations fail with duplicate columns
    bin/rails db:migrate redmine:plugins:migrate RAILS_ENV=test
    bin/rails redmine:plugins:test NAME=redmine_backlogs_ember

The upgrade from the old redmine_backlogs schema is checked with the following. It recreates the test database.

    sh plugins/redmine_backlogs_ember/test/upgrade/verify.sh

For the browser tests, start a Redmine loaded with the [demo data](#demo-data) and run in `frontend/` of this repository:

    npx playwright install --with-deps chromium
    REDMINE_URL=http://127.0.0.1:3000 npx playwright test

## Tested versions

As of 2026-12-29, with Ruby 3.4.13 (Rails 7.2.4 on Redmine 6.1, Rails 8.1.4.1 on the others).

| Application | SQLite 3.46 | MySQL 8.4.13 | PostgreSQL 17.12 | MariaDB 10.5.29 |
|---|---|---|---|---|
| Redmine 7.0.4 | tests, upgrade check | tests, upgrade check, real data upgrade | tests, upgrade check | tests, upgrade check, real data upgrade |
| Redmine 6.1.7 | tests, upgrade check | tests, upgrade check | tests, upgrade check | not tested |
| RedMica 4.2.2 | tests, upgrade check, browser tests | tests, upgrade check | tests, upgrade check | not tested |

- tests: Ruby functional tests (56)
- upgrade check: upgrading test data in the old redmine_backlogs schema (migration 049)
- real data upgrade: a copy of a real Redmine 2.6.10 database (MariaDB 10.5.12)
- browser tests: Playwright (2 scenarios, Chromium)

### Speed with real data

Measured in production mode with the upgraded real data (about 190,000 issues). MariaDB 10.5 was on a par with MySQL 8.4.
These are the MariaDB figures for the project with the most stories (about 10,000).

| Screen | Server response | Until shown in the browser |
|---|---|---|
| Backlog | 0.3 s (data request) | 0.9 s |
| Task board | 1.0 s (data request) | 1.9 s |
| Issue list (in backlog order) | 0.2 s | - |
| Roadmap | 0.3 s | - |

Measured on a single development machine with one user. Load with many concurrent users was not measured.
The real data upgrade itself was checked before the release feature was removed.

## Automated tests (GitHub Actions)

`.github/workflows/test.yml` runs the Ruby tests, the upgrade check, the front end tests and the browser tests.
