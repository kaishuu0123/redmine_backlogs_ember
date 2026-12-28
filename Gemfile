# frozen_string_literal: true

# 旧プラグイン (redmine_backlogs) とは同時に置けない。旧プラグインの gem が原因の分かりにくい
# エラーで止まる前に、ここで理由を知らせて止める (init.rb の読み込みより先に評価される)。
# __dir__ はシンボリックリンクを解決してしまうので、__FILE__ から plugins ディレクトリを求める
if File.exist?(File.expand_path('../redmine_backlogs/init.rb', File.dirname(__FILE__)))
  raise 'Redmine Backlogs Ember replaces the old plugin. Remove plugins/redmine_backlogs ' \
        '(your data stays in the database). / 旧プラグイン plugins/redmine_backlogs を取り除いてください ' \
        '(データは DB に残ります)。'
end

# iCal エクスポート (rb_calendars)
gem 'icalendar'
