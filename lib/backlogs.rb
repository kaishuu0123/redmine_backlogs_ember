module Backlogs
  def version
    Redmine::Plugin.find(:redmine_backlogs).version
  end
  module_function :version

  def development?
    return !Rails.env.production?
  end
  module_function :"development?"

  # 対応バージョンは init.rb の requires_redmine で検査する。設定画面の表示用。
  def platform_support(raise_error = false)
    "#{Redmine::VERSION}. You are running backlogs #{version}"
  end
  module_function :platform_support

  def os
    return :windows if RUBY_PLATFORM =~ /cygwin|windows|mswin|mingw|bccwin|wince|emx/
    return :unix if RUBY_PLATFORM =~ /darwin|linux/
    return :java if RUBY_PLATFORM =~ /java/
    return nil
  end
  module_function :os

  def gems
    installed = {'nokogiri' => false, 'icalendar' => false, 'prawn' => false}
    installed.keys.each{|gem|
      begin
        require gem
        installed[gem] = true
      rescue LoadError
      end
    }
    return installed
  end
  module_function :gems

  def trackers
    return {:task => !!Tracker.find_by_id(RbTask.tracker), :story => !RbStory.trackers.empty?, :default_priority => !IssuePriority.default.nil?}
  end
  module_function :trackers

  def task_workflow(project)
    return false unless RbTask.tracker

    roles = User.current.roles_for_project(@project)
    tracker = Tracker.find(RbTask.tracker)

    [false, true].each{|creator|
      [false, true].each{|assignee|
        tracker.issue_statuses.each {|status|
          status.new_statuses_allowed_to(roles, tracker, creator, assignee).each{|s|
            return true
          }
        }
      }
    }
  end
  module_function :task_workflow

  def migrated?
    available = Dir[File.join(File.dirname(__FILE__), '../db/migrate/*.rb')].collect{|m| Integer(File.basename(m).split('_')[0].gsub(/^0+/, ''))}.sort
    return true if available.size == 0
    available = available[-1]

    ran = Setting.connection.select_values("select version from schema_migrations where version like '%-redmine_backlogs'").map{|v|
      Integer(v.split('-')[0], 10)
    }
    return false if ran.size == 0
    ran = ran.sort[-1]

    return ran >= available
  end
  module_function :migrated?

  def configured?(project=nil)
    return false if Backlogs.gems.values.reject{|installed| installed}.size > 0
    return false if Backlogs.trackers.values.reject{|configured| configured}.size > 0
    return false unless Backlogs.migrated?
    return false unless project.nil? || project.enabled_module_names.include?("backlogs")
    return true
  end
  module_function :configured?

  def platform
    unless @platform
      begin
        ChiliProject::VERSION
        @platform = :chiliproject
      rescue NameError
        @platform = :redmine
      end
    end
    return @platform
  end
  module_function :platform

  class SettingsProxy
    include Singleton

    def [](key)
      key = key.intern if key.is_a?(String)
      settings = safe_load
      # add alternate loading because settings loading on ruby 1.9.3 seems to sometimes convert keys to strings on save.
      return settings[key] || settings[key.to_s]
    end

    def []=(key, value)
      key = key.intern if key.is_a?(String)
      settings = safe_load
      settings[key] = value
      Setting.plugin_redmine_backlogs = settings
    end

    def to_h
      h = safe_load
      h.freeze
      h
    end

    private

    def safe_load
      # At the first migration, the settings table will not exist
      return {} unless Setting.table_exists?

      settings = Setting.plugin_redmine_backlogs.dup
      if settings.is_a?(String)
        Rails.logger.error "Unable to load settings"
        return {}
      end
      settings
    end
  end

  def setting
    SettingsProxy.instance
  end
  module_function :setting

  # 種別の色の初期値 (トラッカー ID を 8 で割った余りで選ぶ)
  TRACKER_COLORS = %w(#667085 #d92d20 #2e6fdb #079455 #dc6803 #7a5af8 #0e9384 #c11574).freeze

  # 設定画面で指定した色。未指定や不正な値の場合は初期値
  def tracker_color(tracker_id)
    color = (setting[:tracker_colors] || {})[tracker_id.to_s].to_s
    color.match?(/\A#\h{6}\z/) ? color : TRACKER_COLORS[tracker_id.to_i % TRACKER_COLORS.size]
  end
  module_function :tracker_color
  def settings
    SettingsProxy.instance.to_h
  end
  module_function :settings
  class RbERB
    def initialize(s)
      @sql = ERB.new(s)
    end
    def to_s
      return @sql.result
    end
  end

  # 終了したスプリントから求めるベロシティと、ポイントあたりの時間
  class Statistics
    # ベロシティの平均に使うスプリントの数
    VELOCITY_SPRINTS = 5

    def initialize(project)
      @project = project
    end

    # 終了日を過ぎた直近のスプリント (新しい順)
    def past_sprints
      @past_sprints ||= RbSprint.where("project_id = ? and not(effective_date is null or sprint_start_date is null) and effective_date < ?", @project.id, Date.today)
        .order("effective_date desc")
        .limit(VELOCITY_SPRINTS).select(&:has_burndown?)
    end

    # そのスプリントで達成したストーリーポイント
    def accepted_points(sprint)
      sprint.burndown.direction = :up
      sprint.burndown.cached_data[:points_accepted][-1].to_f
    end

    def velocity
      return nil if past_sprints.empty?
      past_sprints.sum { |sprint| accepted_points(sprint) } / past_sprints.size
    end

    def hours_per_point
      values = (past_sprints + [@project.active_sprint]).compact.filter_map do |sprint|
        sprint.burndown.direction = :up
        hours = sprint.burndown.cached_data[:hours_remaining][0].to_f
        sprint.burndown.cached_data[:points_committed][0].to_f / hours unless hours == 0.0
      end
      values.sum / values.size unless values.empty?
    end
  end

end
