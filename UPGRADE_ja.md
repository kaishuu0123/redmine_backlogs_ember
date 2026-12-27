# Redmine 7.0 / RedMica 対応版の導入と移行

対象は Redmine 7.0 / RedMica 4.2、DB は MySQL (MariaDB)・PostgreSQL です。

## 主な変更点

- 画面 (マスターバックログ・タスクボード) を React + TypeScript で作り直しました。Redmine 本体の JavaScript には依存しません。
- バーンダウンチャート (スプリント・リリース) と、そのデータの XML / CSV ダウンロードを廃止しました。指標はベロシティのみです。
  - ベロシティの計算に使う履歴テーブル (`rb_issue_history`, `rb_sprint_burndown`) は今後も必要です。削除しないでください。
  - 使わなくなったテーブルやデータも削除していません。
- ビルド済みの JS / CSS を `assets/` に含めているため、本番環境に Node.js は不要です。

## Redmine 2.4 からの移行

前提: 移行元のプラグインの migration が 049 まで適用されていること。移行元で次を実行して確認します。

    select version from schema_migrations where version like '%-redmine_backlogs';

`49-redmine_backlogs` がなければ、移行元を先に 049 まで更新してください。049 より前のスキーマからの直接移行は検証していません。

1. 移行元の DB と添付ファイルをバックアップします。以降はその複製に対して作業してください。
2. Redmine 7.0 を用意し、本体の手順に従って DB を復元します。
   - 2.4 から 7.0 への本体の migration が成功することは、このプラグインとは別に確認が必要です。
   - MySQL の文字コードが `utf8` (utf8mb3) の場合は、本体の手順に従って `utf8mb4` へ変換してください。
3. このプラグインを `plugins/redmine_backlogs` に配置します (ディレクトリ名は固定です)。
4. 次を実行します。

       bundle install
       bin/rails db:migrate RAILS_ENV=production
       bin/rails redmine:plugins:migrate RAILS_ENV=production
       bin/rails assets:precompile RAILS_ENV=production   # 本体の運用手順に合わせて

   プラグインで追加される migration は 050 (履歴カラムの拡張) と 051 (`issues.position` の既定値を 0 に設定) です。
5. Redmine を再起動し、管理 > プラグイン > 設定 でストーリー / タスクのトラッカーを確認して保存します。
6. 管理 > ロールと権限 で Backlogs の権限を確認します。
7. 動作確認: バックログの並び順、スプリント / リリースの所属、ストーリーポイント、統計画面のベロシティ。

カードの PDF 出力は、同梱フォント (DejaVu) に日本語の字形がありません。日本語を出す場合は、
TrueType フォントを `lib/ttf/fallback.ttf` として配置してください。

## 開発

    # テスト (Redmine のルートで実行。test 用 DB に plugin の migration を適用しておく)
    bin/rails redmine:plugins:migrate RAILS_ENV=test
    bin/rails redmine:plugins:test PLUGIN=redmine_backlogs

    # 旧スキーマからの移行検証 (test 環境の DB を作り直すので注意)
    sh plugins/redmine_backlogs/test/upgrade/verify.sh

フロントエンド (`frontend/`、Node.js は `mise.toml` で指定):

    npm ci
    npm test          # 単体テスト
    npm run build     # assets/ へ出力。変更時は出力もコミットする

ブラウザテスト: 捨ててよい DB の Redmine に `frontend/e2e/seed.rb` を投入して起動し、次を実行します。

    npx playwright install --with-deps chromium
    REDMINE_URL=http://127.0.0.1:3000 npx playwright test

seed は admin のパスワードを書き換えます。本番や共用の環境では実行しないでください。
