class ChangeColumnPositionOnIssue < ActiveRecord::Migration[5.2]
  def self.up
    # 旧データに NULL があると NOT NULL 化に失敗するため 0 で埋める
    execute 'UPDATE issues SET position = 0 WHERE position IS NULL'
    change_column :issues, :position, :integer, :null => false, :default => 0
  end

  def self.down
    change_column :issues, :position, :integer, :null => false
  end
end
