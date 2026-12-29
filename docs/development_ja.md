# 開発とテスト

## 開発環境を作る

必要なものは、Ruby 3.2 以降、Node.js 22 (`mise.toml` で指定。画面を変える場合に使う)、Git です。DB は、手元では SQLite が手軽です。

1. Redmine を取得し、このリポジトリを `plugins/` にリンクします。

       git clone --branch 7.0-stable https://github.com/redmine/redmine.git
       git clone https://github.com/kaishuu0123/redmine_backlogs_ember.git redmine_backlogs_ember
       ln -s "$PWD/redmine_backlogs_ember" redmine/plugins/redmine_backlogs_ember
       cd redmine

2. `config/database.yml` を作ります。

       development:
         adapter: sqlite3
         database: db/development.sqlite3
       test:
         adapter: sqlite3
         database: db/test.sqlite3

3. gem を入れて、DB を作ります。以降のコマンドは Redmine の root ディレクトリで実行します。

       bundle install
       bin/rails generate_secret_token
       bin/rails db:migrate redmine:plugins:migrate
       bin/rails redmine:load_default_data REDMINE_LANG=ja

4. 起動します。

       bin/rails server

   http://127.0.0.1:3000 を開き、`admin` / `admin` でログインします (初回はパスワードの変更を求められます)。
   続けて [インストール後の初期設定](../README_ja.md#インストール後の初期設定) をします。

### デモデータを使う

初期設定をせずにすぐ画面を見たい場合は、ブラウザテスト用のデータを入れます。トラッカーの設定と、デモのプロジェクト (`rb-e2e`) ができます。

    bin/rails runner plugins/redmine_backlogs_ember/frontend/e2e/seed.rb

admin のパスワードは `e2e-password` に書き換わります。本番や共用の環境では実行しないでください。

## 画面 (フロントエンド) を変える

画面は React + TypeScript です。ソースは `frontend/`、ビルド結果は `assets/` にあります。このリポジトリの `frontend/` で実行します。

    npm ci
    npm run watch       # 変更のたびに assets/ へビルドする。ブラウザを再読み込みすると反映される
    npm test            # 単体テスト
    npm run typecheck   # 型の確認

ビルド結果もリポジトリに含めています。コミットする前に `npm run build` を実行し、`assets/` も一緒にコミットしてください。

## サーバー側を変える

Ruby のコードは `app/` と `lib/`、画面の文言は `config/locales/` にあります。`init.rb` (権限、メニュー、設定の初期値) を変えた場合は、Redmine を再起動してください。

## テスト

Ruby のテストは、Redmine の root ディレクトリで実行します。test 用の DB は最初に 1 回作ります。

    rm -f db/schema.rb   # 残っていると、plugin の migration が列の重複で失敗する
    bin/rails db:migrate redmine:plugins:migrate RAILS_ENV=test
    bin/rails redmine:plugins:test NAME=redmine_backlogs_ember

旧 redmine_backlogs のスキーマからの移行は、次で検証します。test 用の DB を作り直すので注意してください。

    sh plugins/redmine_backlogs_ember/test/upgrade/verify.sh

ブラウザテストは、[デモデータ](#デモデータを使う) を入れた Redmine を起動してから、このリポジトリの `frontend/` で実行します。

    npx playwright install --with-deps chromium
    REDMINE_URL=http://127.0.0.1:3000 npx playwright test

## 検証したバージョン

2026-12-29 時点。Ruby 3.4.13 を使っています (Rails は Redmine 6.1 が 7.2.4、ほかは 8.1.4.1)。

| 本体 | SQLite 3.46 | MySQL 8.4.13 | PostgreSQL 17.12 | MariaDB 10.5.29 |
|---|---|---|---|---|
| Redmine 7.0.4 | テスト、移行検証 | テスト、移行検証、実データ移行 | テスト、移行検証 | テスト、移行検証、実データ移行 |
| Redmine 6.1.7 | テスト、移行検証 | テスト、移行検証 | テスト、移行検証 | 未検証 |
| RedMica 4.2.2 | テスト、移行検証、ブラウザ | テスト、移行検証 | テスト、移行検証 | 未検証 |

- テスト: Ruby の機能テスト (54 件)
- 移行検証: 旧 redmine_backlogs のスキーマ (migration 049) のテストデータからの移行
- 実データ移行: Redmine 2.6.10 (MariaDB 10.5.12) の実データの複製からの移行
- ブラウザ: Playwright (2 シナリオ、Chromium)

MariaDB では、実データでの画面表示と表示速度、production モード、トランザクション分離レベルの設定は確認していません。
実データ移行は、リリース機能を外す前のコードで確認しました。
