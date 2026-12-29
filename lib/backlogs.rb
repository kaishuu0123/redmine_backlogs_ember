module Backlogs
  # 種別の色の初期値 (トラッカー ID を 8 で割った余りで選ぶ)
  TRACKER_COLORS = %w(#667085 #d92d20 #2e6fdb #079455 #dc6803 #7a5af8 #0e9384 #c11574).freeze

  def self.version
    Redmine::Plugin.find(:redmine_backlogs_ember).version
  end

  def self.setting
    SettingsProxy.instance
  end

  def self.settings
    setting.to_h
  end

  # 使い始めるのに必要な設定ができているか
  def self.trackers
    {
      :task => Tracker.exists?(:id => RbTask.tracker),
      :story => !RbStory.trackers.empty?,
      :default_priority => !IssuePriority.default.nil?
    }
  end

  def self.migrated?
    available = Dir[File.join(__dir__, '../db/migrate/*.rb')].map { |path| File.basename(path).to_i }.max
    return true unless available

    ran = Setting.connection.select_values("select version from schema_migrations where version like '%-redmine_backlogs_ember'").
      map(&:to_i).max

    !ran.nil? && ran >= available
  end

  def self.configured?(project = nil)
    return false unless trackers.values.all?
    return false unless migrated?

    project.nil? || project.module_enabled?('backlogs')
  end

  # 設定画面で指定した色。未指定や不正な値の場合は初期値
  def self.tracker_color(tracker_id)
    color = (setting[:tracker_colors] || {})[tracker_id.to_s].to_s
    color.match?(/\A#\h{6}\z/) ? color : TRACKER_COLORS[tracker_id.to_i % TRACKER_COLORS.size]
  end
end
