# プラグイン ID が redmine_backlogs だった頃の記録 (migration の実行記録と設定) を引き継ぐ。
# 引き継がずに migration を実行すると、すべて未適用とみなされて最初からやり直しになる。
module BacklogsLegacyId
  OLD_ID = 'redmine_backlogs'
  NEW_ID = 'redmine_backlogs_ember'
  MINIMUM_VERSION = 49
  COMMAND = 'bin/rails redmine:backlogs:take_over RAILS_ENV=production'

  def self.versions
    connection = ActiveRecord::Base.connection
    return [] unless connection.table_exists?('schema_migrations')

    # LIKE の _ は任意の1文字なので、末尾の一致をもう一度確かめる
    connection.select_values("select version from schema_migrations where version like '%-#{OLD_ID}'").
      select { |v| v.end_with?("-#{OLD_ID}") }
  end

  def self.pending?
    versions.any?
  end

  def self.message
    <<~MESSAGE
      This database still has records of the plugin under its old ID "#{OLD_ID}".
      Nothing has been changed. Back up the database, then run:

        #{COMMAND}
        bin/rails redmine:plugins:migrate RAILS_ENV=production

      旧 ID "#{OLD_ID}" の記録が残っています。何も変更していません。
      DB をバックアップしてから、上の 2 つのコマンドを順に実行してください。
    MESSAGE
  end

  # 戻り値は引き継いだ migration の件数。引き継ぐものがなければ 0
  def self.take_over!
    old = versions
    return 0 if old.empty?

    latest = old.map(&:to_i).max
    if latest < MINIMUM_VERSION
      raise "The old plugin is at migration #{latest}. Update it to #{MINIMUM_VERSION} with the old plugin first. " \
            "(旧プラグイン側で migration #{MINIMUM_VERSION} まで更新してください)"
    end

    connection = ActiveRecord::Base.connection
    ActiveRecord::Base.transaction do
      old.each do |version|
        renamed = "#{version.to_i}-#{NEW_ID}"
        connection.delete("delete from schema_migrations where version = #{connection.quote(renamed)}")
        connection.update("update schema_migrations set version = #{connection.quote(renamed)} where version = #{connection.quote(version)}")
      end
      take_over_settings
    end
    Setting.clear_cache
    old.size
  end

  def self.take_over_settings
    old = Setting.where(:name => "plugin_#{OLD_ID}")
    return unless old.exists?

    Setting.where(:name => "plugin_#{NEW_ID}").delete_all
    old.update_all(:name => "plugin_#{NEW_ID}")
  end
  private_class_method :take_over_settings
end
