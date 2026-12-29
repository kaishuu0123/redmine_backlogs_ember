module Backlogs
  # プラグイン設定の読み書き。キーは文字列でもシンボルでもよい
  class SettingsProxy
    include Singleton

    def [](key)
      settings = load_settings
      # 保存のしかたによってキーがシンボルのことも文字列のこともある
      settings[key.to_sym] || settings[key.to_s]
    end

    def []=(key, value)
      settings = load_settings
      settings[key.to_sym] = value
      Setting.plugin_redmine_backlogs_ember = settings
    end

    def to_h
      load_settings.freeze
    end

    private

    def load_settings
      # 最初の migration の時点では、settings テーブルがまだない
      return {} unless Setting.table_exists?

      settings = Setting.plugin_redmine_backlogs_ember.dup
      return settings unless settings.is_a?(String)

      Rails.logger.error('Unable to load settings')
      {}
    end
  end
end
