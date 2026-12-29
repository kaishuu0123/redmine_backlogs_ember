# redmine_backlogs からの移行

対象は Redmine 6.1・7.0 / RedMica 4.2、DB は MySQL・MariaDB・PostgreSQL です。確認した組み合わせは [検証したバージョン](development_ja.md#検証したバージョン) を参照してください。

English: [upgrade.md](upgrade.md)

## 主な変更点

- 画面 (バックログ・かんばん) を React + TypeScript で作り直しました。Redmine 本体の JavaScript には依存しません。
- バーンダウンチャートと、そのデータの XML / CSV ダウンロードを廃止しました。指標はベロシティのみです。
  - 日ごとの履歴テーブル (`rb_issue_history`, `rb_sprint_burndown`) は migration 052 で削除します。元に戻すには DB のバックアップが必要です。
  - チケットの「残り時間に基づくベロシティ」の表示は廃止しました。
- リリース機能 (リリースの画面、複数リリース表示、チケットのリリース欄) を廃止しました。テーブルと `issues.release_id` のデータは残します。リリースで絞り込んで保存したクエリは、画面に条件が出ないまま絞り込みが効くので、作り直してください。
- 「バックログの共有」(子プロジェクトのストーリーの表示、プロジェクトをまたぐスプリントの共有) を廃止しました。各プロジェクトのバックログとかんばんには、そのプロジェクトのストーリーだけが表示されます。共有を使っていた場合は見え方が変わります。データは削除しません。あわせて「バックログにプロジェクト名を表示」の設定もなくなりました。
- それ以外の使わなくなったテーブルやデータは、削除せず残しています。
- ビルド済みの JS / CSS を `assets/` に含めているため、本番環境に Node.js は不要です。

## プラグイン ID の引き継ぎ

プラグイン ID は `redmine_backlogs` から `redmine_backlogs_ember` に変わりました。旧 ID の記録 (migration の実行記録と設定) は、下の `redmine:backlogs:take_over` で引き継ぎます。

前提: 移行元のプラグインの migration が 049 まで適用されていること。移行元で次を実行して確認します。

    select version from schema_migrations where version like '%-redmine_backlogs';

`49-redmine_backlogs` がなければ、移行元を先に 049 まで更新してください。049 より前のスキーマからの直接移行は検証していません。

Redmine 2.6.10 (MariaDB 10.5) の実データを、Redmine 7.0 へ移行できることを、MySQL 8.4 と MariaDB 10.5 で確認しています。

### take_over とは

Redmine はプラグインの migration の実行記録を `49-redmine_backlogs` のようにプラグイン ID 付きで保存し、設定も `plugin_redmine_backlogs` という名前で保存します。ID が変わったままでは未導入とみなされ、migration が最初からやり直しになります。`redmine:backlogs:take_over` は、この記録と設定の名前を新しい ID に書き換えるコマンドです。チケットなどのデータは変更しません。引き継ぐものがなければ何もしないので、何度実行しても問題ありません。

### 手順

1. 移行元の DB と添付ファイルをバックアップします。以降はその複製に対して作業してください。
2. Redmine 6.1 または 7.0 を用意し、本体の手順に従って DB を復元します。MySQL / MariaDB では `config/database.yml` の[分離レベル](#トランザクション分離レベル-mysql--mariadb)も確認してください。旧版からの本体の migration が成功することは、このプラグインとは別に確認が必要です。
3. MySQL / MariaDB で文字コードが `utf8` (`utf8mb3`) の場合は、ここで `utf8mb4` へ変換します ([文字コード](#文字コード-mysql--mariadb))。本体の `db:migrate` より前に行います。
4. 本体のテーブルと名前が衝突する、旧プラグインのテーブルがないか確認します ([テーブル名の衝突](#テーブル名の衝突))。
5. 旧プラグインの `plugins/redmine_backlogs` を取り除き、このプラグインを `plugins/redmine_backlogs_ember` に配置します (ディレクトリ名は固定です)。両方を同時には置けません。旧プラグインが残っていると、起動や `bundle install` が理由を示して止まります。`take_over` に旧プラグインのファイルは必要ありません (DB の記録だけを使います)。
6. 次を実行します。

       bundle install
       bin/rails db:migrate RAILS_ENV=production
       bin/rails redmine:backlogs:take_over RAILS_ENV=production
       bin/rails redmine:plugins:migrate RAILS_ENV=production
       bin/rails assets:precompile RAILS_ENV=production   # 本体の運用手順に合わせて

   `take_over` を忘れた場合、`redmine:plugins:migrate` は何も変更せずに止まり、実行するコマンドを表示します。引き継いだ後は旧プラグインに戻せません (戻すには DB のバックアップが必要です)。

   プラグインで追加される migration は 050 (履歴カラムの拡張)、051 (`issues.position` の既定値を 0 に設定)、052 (履歴テーブルの削除) です。
7. Redmine を再起動し、管理 > プラグイン > 設定 でストーリー / タスクのトラッカーを確認して保存します。
8. 管理 > ロールと権限 で Backlogs の権限を確認します。
9. 動作確認: バックログの並び順、スプリントの所属、ストーリーポイント、ロードマップのベロシティ。

### 手順の補足

#### テーブル名の衝突

古いプラグインのテーブルが、新しい Redmine 本体のテーブルと同じ名前だと、`db:migrate` が `Table '...' already exists` で止まります。確認した例は `redmine_webhook` プラグインの `webhooks` テーブルです (Redmine 7.0 は本体に Webhook 機能があります)。

    show tables like 'webhooks';
    select * from webhooks;   -- 登録内容を控える
    rename table webhooks to webhooks_redmine_webhook_plugin;

移行後に、控えた内容を本体の Webhook に登録し直してください。ほかのテーブルで止まった場合も、同じように内容を確認してから別名にします。

#### 文字コード (MySQL / MariaDB)

`utf8` (`utf8mb3`) のテーブルには、絵文字などの 4 バイト文字を保存できず、エラーになります。移行に合わせて `utf8mb4` へ変換してください。

    -- 現状の確認 (以下の redmine は、自分の DB 名に置き換える)
    select table_collation, count(*) from information_schema.tables where table_schema = 'redmine' group by 1;

    -- 変換用の SQL を作る (出力された文を実行する)
    select concat('alter table `', table_name, '` convert to character set utf8mb4 collate utf8mb4_general_ci;')
      from information_schema.tables where table_schema = 'redmine' and table_type = 'BASE TABLE';
    alter database redmine character set utf8mb4 collate utf8mb4_general_ci;

あわせて `config/database.yml` に `encoding: utf8mb4` を指定します。接続側が `utf8` のままだと、変換してもエラーになります。

#### トランザクション分離レベル (MySQL / MariaDB)

Redmine は分離レベルを `READ COMMITTED` にすることを推奨しています。`config/database.yml.example` にある指定名 `transaction_isolation` は、MariaDB 10.5 では使えず接続エラーになります。MariaDB 10.5 では `tx_isolation` を指定してください。

    production:
      adapter: mysql2
      # ...
      encoding: utf8mb4
      variables:
        tx_isolation: "READ-COMMITTED"          # MariaDB 10.5
        # transaction_isolation: "READ-COMMITTED"   # MySQL
