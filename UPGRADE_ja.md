# Redmine 6.1・7.0 / RedMica 対応版の導入と移行

対象は Redmine 6.1・7.0 / RedMica 4.2、DB は MySQL・PostgreSQL です。確認した組み合わせは [README_ja.md の「検証したバージョン」](README_ja.md#検証したバージョン) を参照してください。

## 主な変更点

- 画面 (マスターバックログ・タスクボード) を React + TypeScript で作り直しました。Redmine 本体の JavaScript には依存しません。
- バーンダウンチャート (スプリント・リリース) と、そのデータの XML / CSV ダウンロードを廃止しました。指標はベロシティのみです。
  - 日ごとの履歴テーブル (`rb_issue_history`, `rb_sprint_burndown`) は migration 052 で削除します。元に戻すには DB のバックアップが必要です。
  - チケットの「残り時間に基づくベロシティ」の表示は廃止しました。
- 「バックログの共有」(子プロジェクトのストーリーの表示、プロジェクトをまたぐスプリントとリリースの共有) を廃止しました。各プロジェクトのバックログとかんばんには、そのプロジェクトのストーリーだけが表示されます。共有を使っていた場合は見え方が変わります。データは削除しません。あわせて「バックログにプロジェクト名を表示」の設定もなくなりました。
- それ以外の使わなくなったテーブルやデータは、削除せず残しています。
- ビルド済みの JS / CSS を `assets/` に含めているため、本番環境に Node.js は不要です。

## 旧 redmine_backlogs からの移行

プラグイン ID は `redmine_backlogs` から `redmine_backlogs_ember` に変わりました。旧 ID の記録 (migration の実行記録と設定) は、下の `redmine:backlogs:take_over` で引き継ぎます。

前提: 移行元のプラグインの migration が 049 まで適用されていること。移行元で次を実行して確認します。

    select version from schema_migrations where version like '%-redmine_backlogs';

`49-redmine_backlogs` がなければ、移行元を先に 049 まで更新してください。049 より前のスキーマからの直接移行は検証していません。

Redmine 2.6.10 (MariaDB 10.5) の実データを、Redmine 7.0 (MySQL 8.4) へ移行できることを確認しています。

### take_over とは

Redmine はプラグインの migration の実行記録を `49-redmine_backlogs` のようにプラグイン ID 付きで保存し、設定も `plugin_redmine_backlogs` という名前で保存します。ID が変わったままでは未導入とみなされ、migration が最初からやり直しになります。`redmine:backlogs:take_over` は、この記録と設定の名前を新しい ID に書き換えるコマンドです。チケットなどのデータは変更しません。引き継ぐものがなければ何もしないので、何度実行しても問題ありません。

### 本体の migration の前に確認すること

#### テーブル名の衝突

古いプラグインのテーブルが、新しい Redmine 本体のテーブルと同じ名前だと、`db:migrate` が `Table '...' already exists` で止まります。確認した例は `redmine_webhook` プラグインの `webhooks` テーブルです (Redmine 7.0 は本体に Webhook 機能があります)。

    show tables like 'webhooks';
    select * from webhooks;   -- 登録内容を控える
    rename table webhooks to webhooks_redmine_webhook_plugin;

移行後に、控えた内容を本体の Webhook に登録し直してください。ほかのテーブルで止まった場合も、同じように内容を確認してから別名にします。

#### 文字コード (MySQL / MariaDB)

`utf8` (`utf8mb3`) のテーブルには、絵文字などの 4 バイト文字を保存できず、エラーになります。移行に合わせて `utf8mb4` へ変換してください。

    -- 現状の確認
    select table_collation, count(*) from information_schema.tables where table_schema = 'redmine' group by 1;

    -- 変換用の SQL を作る (出力された文を実行する)
    select concat('alter table `', table_name, '` convert to character set utf8mb4 collate utf8mb4_general_ci;')
      from information_schema.tables where table_schema = 'redmine' and table_type = 'BASE TABLE';
    alter database redmine character set utf8mb4 collate utf8mb4_general_ci;

あわせて `config/database.yml` に `encoding: utf8mb4` を指定します。接続側が `utf8` のままだと、変換してもエラーになります。

### 手順

1. 移行元の DB と添付ファイルをバックアップします。以降はその複製に対して作業してください。
2. Redmine 6.1 または 7.0 を用意し、本体の手順に従って DB を復元します。
   - 旧版からの本体の migration が成功することは、このプラグインとは別に確認が必要です。
   - MySQL の文字コードが `utf8` (utf8mb3) の場合は、本体の手順に従って `utf8mb4` へ変換してください。
3. 旧プラグインの `plugins/redmine_backlogs` を取り除き、このプラグインを `plugins/redmine_backlogs_ember` に配置します (ディレクトリ名は固定です)。両方を同時には置けません。旧プラグインが残っていると、起動や `bundle install` が理由を示して止まります。`take_over` に旧プラグインのファイルは必要ありません (DB の記録だけを使います)。
4. 次を実行します。

       bundle install
       bin/rails db:migrate RAILS_ENV=production
       bin/rails redmine:backlogs:take_over RAILS_ENV=production
       bin/rails redmine:plugins:migrate RAILS_ENV=production
       bin/rails assets:precompile RAILS_ENV=production   # 本体の運用手順に合わせて

   `take_over` を忘れた場合、`redmine:plugins:migrate` は何も変更せずに止まり、実行するコマンドを表示します。引き継いだ後は旧プラグインに戻せません (戻すには DB のバックアップが必要です)。

   プラグインで追加される migration は 050 (履歴カラムの拡張)、051 (`issues.position` の既定値を 0 に設定)、052 (履歴テーブルの削除) です。
5. Redmine を再起動し、管理 > プラグイン > 設定 でストーリー / タスクのトラッカーを確認して保存します。
6. 管理 > ロールと権限 で Backlogs の権限を確認します。
7. 動作確認: バックログの並び順、スプリント / リリースの所属、ストーリーポイント、ロードマップのベロシティ。

## 開発

    # テスト (Redmine のルートで実行。test 用 DB に plugin の migration を適用しておく)
    bin/rails redmine:plugins:migrate RAILS_ENV=test
    bin/rails redmine:plugins:test PLUGIN=redmine_backlogs_ember

    # 旧スキーマからの移行検証 (test 環境の DB を作り直すので注意)
    sh plugins/redmine_backlogs_ember/test/upgrade/verify.sh

フロントエンド (`frontend/`、Node.js は `mise.toml` で指定):

    npm ci
    npm test          # 単体テスト
    npm run build     # assets/ へ出力。変更時は出力もコミットする

ブラウザテスト: 捨ててよい DB の Redmine に `frontend/e2e/seed.rb` を投入して起動し、次を実行します。

    npx playwright install --with-deps chromium
    REDMINE_URL=http://127.0.0.1:3000 npx playwright test

seed は admin のパスワードを書き換えます。本番や共用の環境では実行しないでください。
