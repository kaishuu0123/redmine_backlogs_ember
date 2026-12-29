# Development and tests

## Tests

    # Ruby tests (run in the Redmine root, after applying the plugin migrations to the test database)
    bin/rails redmine:plugins:migrate RAILS_ENV=test
    bin/rails redmine:plugins:test PLUGIN=redmine_backlogs_ember

    # upgrade check from the old schema (recreates the test database)
    sh plugins/redmine_backlogs_ember/test/upgrade/verify.sh

## Front end

The screens are written in React and TypeScript. The source is in `frontend/`, the build output in `assets/`.
The Node.js version is set in `mise.toml`.

    cd frontend
    npm ci
    npm test          # unit tests
    npm run build     # writes to assets/; commit the output when you change it

## Browser tests

Load `frontend/e2e/seed.rb` into a Redmine with a disposable database, start it and run in `frontend/`:

    npx playwright install --with-deps chromium
    REDMINE_URL=http://127.0.0.1:3000 npx playwright test

The seed overwrites the admin password. Do not run it on a production or shared environment.

## Tested versions

As of 2026-12-29, with Ruby 3.4.13 (Rails 7.2.4 on Redmine 6.1, Rails 8.1.4.1 on the others).

| Application | SQLite 3.46 | MySQL 8.4.13 | PostgreSQL 17.12 | MariaDB 10.5.29 |
|---|---|---|---|---|
| Redmine 7.0.4 | tests, upgrade check | tests, upgrade check, real data upgrade | tests, upgrade check | tests, upgrade check, real data upgrade |
| Redmine 6.1.7 | tests, upgrade check | tests, upgrade check | tests, upgrade check | not tested |
| RedMica 4.2.2 | tests, upgrade check, browser tests | tests, upgrade check | tests, upgrade check | not tested |

- tests: Ruby functional tests (54)
- upgrade check: upgrading test data in the old redmine_backlogs schema (migration 049)
- real data upgrade: a copy of a real Redmine 2.6.10 database (MariaDB 10.5.12)
- browser tests: Playwright (2 scenarios, Chromium)

On MariaDB, the screens and their speed with real data, production mode and the transaction isolation setting
have not been checked. The real data upgrade was checked before the release feature was removed.
