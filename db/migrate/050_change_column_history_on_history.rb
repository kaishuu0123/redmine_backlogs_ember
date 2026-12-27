class ChangeColumnHistoryOnHistory < ActiveRecord::Migration[5.2]
  def self.up
    # :mediumtext は PostgreSQL に存在しない型。limit 指定なら MySQL では mediumtext、
    # PostgreSQL / SQLite では text になる。
    change_column :rb_issue_history, :history, :text, :limit => 16.megabytes - 1
  end

  def self.down
    change_column :rb_issue_history, :history, :text
  end
end
