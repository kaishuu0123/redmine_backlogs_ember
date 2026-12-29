class MigrateReleases < ActiveRecord::Migration[5.2]
  # リリース機能は外したので、migration に必要な分だけのモデルをここに持つ
  class Release < ActiveRecord::Base
    self.table_name = 'releases'
    belongs_to :project, :optional => true
  end

  def self.up
    add_column :releases, :status, :string, :null => false, :default => 'open'
    add_column :releases, :description, :text

    puts "Migrating implicit releases..."
    integrate_implicit_stories
    puts "Migration of implicit releases done."
  end

  def self.down
    remove_columns :releases, :status
    remove_columns :releases, :description
  end

  # 日付で対応していたリリースを、ストーリーとの関連に置き換える (新しいリリースから順に)
  def self.integrate_implicit_stories
    Release.reset_column_information
    Release.order(:release_end_date => :desc).each do |release|
      # プロジェクトが削除されて残ったリリース
      next release.delete if release.project.nil?

      versions = release.project.versions.select do |v|
        v.due_date && v.due_date >= release.release_start_date.to_date && v.due_date <= release.release_end_date.to_date
      end
      # コールバックを通さずに列だけを更新する (まだない列に触れないように)
      Issue.where(:fixed_version_id => versions.map(&:id), :tracker_id => RbStory.trackers, :release_id => nil).
        update_all(['release_id = ?', release.id])
    end
  end
end
