require 'benchmark'
require 'yaml'

class RbAddHistory < ActiveRecord::Migration[5.2]
  def self.up
    #drop_table :rb_journals if ActiveRecord::Base.connection.table_exists?('rb_journals')

    unless ActiveRecord::Base.connection.table_exists?('rb_issue_history')
      create_table :rb_issue_history do |t|
        t.column :issue_id,    :integer, :default => 0,  :null => false
        t.text   :history
      end
      add_index :rb_issue_history, :issue_id, :unique => true
    end

    unless ActiveRecord::Base.connection.table_exists?('rb_sprint_burndown')
      create_table :rb_sprint_burndown do |t|
        t.column :version_id,    :integer, :default => 0,  :null => false
        t.text   :stories
        t.text   :burndown
        t.timestamps
      end
      add_index :rb_sprint_burndown, :version_id, :unique => true
    end

    #migration 40 wants to add release-issue relation. issue_history tracks this, so the relation needs to be there before a history migration is performed
    unless ActiveRecord::Base.connection.column_exists?(:issues, :release_id)
      add_column :issues, :release_id, :integer
    end

    # 履歴の再構築はしない (履歴テーブルは 052 で削除する)
  end

  def self.down
  end
end
