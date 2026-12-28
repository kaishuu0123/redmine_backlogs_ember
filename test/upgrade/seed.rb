# 旧版が書いた形式の行を SQL で直接入れる (現行モデルのコールバックを通さない)
require 'redmine/default_data/loader'
Redmine::DefaultData::Loader.load('en')

C = ActiveRecord::Base.connection
def insert(table, attrs)
  cols = attrs.keys.map { |k| C.quote_column_name(k) }.join(',')
  vals = attrs.values.map { |v| C.quote(v) }.join(',')
  C.execute("insert into #{table} (#{cols}) values (#{vals})")
end

now = Time.utc(2014, 3, 1, 10, 0, 0)
story_tracker, task_tracker = Tracker.order(:position).to_a.values_at(1, 2)
admin = User.find_by!(:admin => true)
priority = IssuePriority.first.id

insert :projects, :id => 1, :name => 'Legacy', :identifier => 'legacy', :is_public => true, :status => 1, :lft => 1, :rgt => 2, :created_on => now, :updated_on => now
[story_tracker.id, task_tracker.id].each { |t| insert :projects_trackers, :project_id => 1, :tracker_id => t }
%w(issue_tracking backlogs).each { |m| insert :enabled_modules, :project_id => 1, :name => m }
insert :versions, :id => 1, :project_id => 1, :name => 'Sprint 2014', :status => 'open', :sharing => 'none', :sprint_start_date => Date.new(2014, 2, 24), :effective_date => Date.new(2014, 3, 7), :created_on => now, :updated_on => now
insert :releases, :id => 1, :project_id => 1, :name => 'Release 2014', :release_start_date => Date.new(2014, 1, 1), :release_end_date => Date.new(2014, 6, 30), :status => 'open', :sharing => 'none', :created_at => now, :updated_at => now

issue = lambda do |id, attrs|
  insert :issues, { :id => id, :project_id => 1, :subject => "Issue #{id}", :author_id => admin.id, :priority_id => priority,
                    :status_id => story_tracker.default_status_id, :lock_version => 0, :done_ratio => 0, :is_private => false,
                    :root_id => id, :lft => 1, :rgt => 2, :created_on => now, :updated_on => now }.merge(attrs)
end
issue.call 1, :tracker_id => story_tracker.id, :story_points => 5.0, :fixed_version_id => 1, :release_id => 1, :position => 200, :rgt => 4
issue.call 2, :tracker_id => story_tracker.id, :story_points => 3.0, :position => 300
issue.call 3, :tracker_id => story_tracker.id, :story_points => 2.0, :position => 100
issue.call 4, :tracker_id => task_tracker.id, :parent_id => 1, :root_id => 1, :lft => 2, :rgt => 3, :fixed_version_id => 1, :remaining_hours => 4.0, :estimated_hours => 8.0, :position => 400

history = [{ :date => Date.new(2014, 2, 23), :origin => :rebuild },
           { :date => Date.new(2014, 3, 1), :estimated_hours => 8.0, :remaining_hours => 4.0, :story_points => 5.0, :sprint => 1,
             :status_open => true, :status_success => false, :tracker => :story, :origin => :default, :hours => 4.0 }]
insert :rb_issue_history, :issue_id => 1, :history => history.to_yaml
insert :rb_sprint_burndown, :version_id => 1, :stories => [1].to_yaml, :burndown => { :up => { :hours_remaining => [4.0], :points_committed => [5.0], :points_accepted => [0.0], :points_resolved => [0.0] }, :down => {}, :days => [Date.new(2014, 3, 1)] }.to_yaml, :created_at => now, :updated_at => now
insert :rb_releases_multiview, :project_id => 1, :name => 'Both', :description => 'd', :release_ids => [1].to_yaml
insert :rb_project_settings, :project_id => 1, :show_stories_from_subprojects => false, :show_in_scrum_stats => true

settings = ActiveSupport::HashWithIndifferentAccess.new(
  :story_trackers => [story_tracker.id.to_s], :task_tracker => task_tracker.id.to_s, :story_points => '1,2,3,5,8',
  :points_burn_direction => 'down', :sprint_sort_order => 'asc')
insert :settings, :name => 'plugin_redmine_backlogs', :value => settings.to_yaml, :updated_on => now
insert :user_preferences, :user_id => admin.id, :others => { :backlogs_task_color => '#AABBCC' }.to_yaml, :hide_mail => true

# 主キーを指定して入れたので PostgreSQL のシーケンスを合わせる
%w(projects versions releases issues).each { |t| C.reset_pk_sequence!(t) } if C.respond_to?(:reset_pk_sequence!)
puts 'seeded'

# 旧版の DB と同じように、migration の実行記録を旧 ID にする
C.select_values("select version from schema_migrations where version like '%-redmine_backlogs_ember'").each do |v|
  C.execute("update schema_migrations set version = #{C.quote("#{v.to_i}-redmine_backlogs")} where version = #{C.quote(v)}")
end
