# Redmine Backlogs Ember

Redmine でアジャイル開発をするためのプラグインです。Redmine 6.1・7.0 と RedMica 4.2 に対応しています。

[Redmine Backlogs](https://github.com/backlogs/redmine_backlogs) の [maedadev 版](https://github.com/maedadev/redmine_backlogs) を大きく作り直したフォークです ([由来](#由来))。名前は、暖炉の奥の太い薪 (backlog) に残る火 (ember) から取っています。

English: [README.md](README.md)

## 主な機能

- バックログ: ドラッグ＆ドロップでの並び替え、スプリントの計画、その場での編集
- かんばん: タスクの追加、ステータス間の移動、作業時間の記録
- ストーリーポイントと、ロードマップでのベロシティ表示

## スクリーンショット

### バックログ

![バックログ](screenshots/ja/backlogs.png)

### かんばん

![かんばん](screenshots/ja/taskboard.png)

## 動作環境

- Redmine 6.1 以降
  - 6.1
  - 7.0
- RedMica 4.2
- Ruby 3.2 以降 (RedMica 4.2 は 3.3 以降)
- MySQL、MariaDB、PostgreSQL、SQLite

検証したバージョンと組み合わせは [検証したバージョン](docs/development_ja.md#検証したバージョン) を参照してください。

ビルド済みの JavaScript と CSS をリポジトリに含めているため、動かすのに Node.js は不要です。

## インストール

以前に redmine_backlogs を使っていた場合は、代わりに [移行手順](docs/upgrade_ja.md) を読んでください。

ディレクトリ名は `redmine_backlogs_ember` にしてください。Redmine の root ディレクトリで実行します。

    git clone https://github.com/kaishuu0123/redmine_backlogs_ember.git plugins/redmine_backlogs_ember
    bundle install
    bin/rails redmine:plugins:migrate RAILS_ENV=production
    bin/rails assets:precompile RAILS_ENV=production   # 本体の運用手順に合わせて

実行したら Redmine を再起動します。

### インストール後の初期設定

Redmine を再起動したら、使い始める前に次の設定をします。足りないと、バックログのメニューが出なかったり、チケットを作れなかったりします。

1. 管理 > 選択肢の値: チケットの優先度のどれかを「デフォルト値」にします。
2. 管理 > トラッカー: ストーリー用とタスク用のトラッカー (例: ストーリー、タスク) を用意し、デフォルトのステータスと、ロールごとのワークフローを設定します。ワークフローがないとステータスを変えられません (かんばんでカードを動かせません)。新規作成画面の「ワークフローをここからコピー」が手軽です。
3. 管理 > プラグイン > 設定: ストーリーとして扱うトラッカーと、タスクとして扱うトラッカーを選びます。タスク用のトラッカーは、ストーリー用と別にします。
4. 管理 > ロールと権限: Backlogs の権限を付けます。
5. 各プロジェクトの「設定」: Backlogs モジュールを有効にし、ストーリー用とタスク用のトラッカーも有効にします。

## ドキュメント

- [redmine_backlogs からの移行](docs/upgrade_ja.md)
- [作り直しで落とした機能](docs/removed-features_ja.md)
- [開発、テスト、検証したバージョン](docs/development_ja.md)

## 由来

1. [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs): 元の版です。履歴は 2009 年の Mark Maglana のコミットまでさかのぼります。
2. [maedadev/redmine_backlogs](https://github.com/maedadev/redmine_backlogs): 上記のフォークで、Redmine 4.1、5、Rails 7.1 などへの対応が続けられました。
3. Redmine Backlogs Ember: maedadev 版を元に作り直したものです。

maedadev 版を元にしたのは、新しい Redmine への対応が進んでいたためです。このリポジトリの履歴は maedadev 版の取り込みから始まります。それより前の履歴は、上記のリポジトリを参照してください。

## 作者

Redmine Backlogs Ember は kaishuu0123 が開発しています。質問や不具合の報告は、このリポジトリにお願いします。元の Redmine Backlogs と maedadev 版の作者は Ember に関わっていないので、Ember の件で問い合わせないでください。

元になった [Redmine Backlogs](https://github.com/backlogs/redmine_backlogs) の作者は、friflaj (Emiliano Heyns), Mark Maglana, John Yani, mikoto20000, Frank Blendinger, Bo Hansen, stevel, Patrick Atamaniuk と、多くの貢献者の皆さんです ([CREDITS.txt](CREDITS.txt))。[maedadev 版](https://github.com/maedadev/redmine_backlogs/graphs/contributors) は、そのリポジトリの貢献者の皆さんが保守してきました。

## ライセンス

GPL v2 です ([LICENSE.txt](LICENSE.txt))。
