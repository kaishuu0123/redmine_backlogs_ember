# 日ごとの履歴はバーンダウン用で、もう使わない
class DropHistoryTables < ActiveRecord::Migration[5.2]
  def self.up
    drop_table :rb_issue_history, :if_exists => true
    drop_table :rb_sprint_burndown, :if_exists => true
  end

  # 中身は戻らない。アンインストールで過去の migration を巻き戻せるように、空のテーブルだけ作る
  def self.down
    create_table :rb_issue_history do |t|
      t.column :issue_id, :integer, :default => 0, :null => false
      t.column :history, :text, :limit => 16.megabytes - 1
    end
    add_index :rb_issue_history, :issue_id, :unique => true

    create_table :rb_sprint_burndown do |t|
      t.column :version_id, :integer, :default => 0, :null => false
      t.column :stories, :text
      t.column :burndown, :text
      t.timestamps :null => true
    end
    add_index :rb_sprint_burndown, :version_id, :unique => true
  end
end
