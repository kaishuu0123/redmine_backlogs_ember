# 開発とテスト

## テスト

    # Ruby のテスト (Redmine の root ディレクトリで実行。test 用 DB に plugin の migration を適用しておく)
    bin/rails redmine:plugins:migrate RAILS_ENV=test
    bin/rails redmine:plugins:test PLUGIN=redmine_backlogs_ember

    # 旧スキーマからの移行検証 (test 環境の DB を作り直すので注意)
    sh plugins/redmine_backlogs_ember/test/upgrade/verify.sh

## フロントエンド

画面は React + TypeScript です。ソースは `frontend/`、ビルド結果は `assets/` にあります。Node.js のバージョンは `mise.toml` で指定しています。

    cd frontend
    npm ci
    npm test          # 単体テスト
    npm run build     # assets/ へ出力。変更時は出力もコミットする

## ブラウザテスト

捨ててよい DB の Redmine に `frontend/e2e/seed.rb` を投入して起動し、`frontend/` で次を実行します。

    npx playwright install --with-deps chromium
    REDMINE_URL=http://127.0.0.1:3000 npx playwright test

seed は admin のパスワードを書き換えます。本番や共用の環境では実行しないでください。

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
