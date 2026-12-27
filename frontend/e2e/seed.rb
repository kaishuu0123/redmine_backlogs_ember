# E2E 用のデータを作る。専用の (捨ててよい) DB に対して実行すること:
#   bin/rails runner plugins/redmine_backlogs/frontend/e2e/seed.rb
require 'redmine/default_data/loader'
Redmine::DefaultData::Loader.load('en') if Redmine::DefaultData::Loader.no_data?

User.find_by(:login => 'admin').update!(:password => 'e2e-password', :password_confirmation => 'e2e-password', :must_change_passwd => false, :language => 'en')
User.current = User.find_by(:login => 'admin')

trackers = Tracker.order(:position).to_a
story, task = trackers[1], trackers[2]
# 既定のワークフローで全トラッカーの遷移が入っている
Setting.plugin_redmine_backlogs = ActiveSupport::HashWithIndifferentAccess.new(
  :story_trackers => [story.id.to_s], :task_tracker => task.id.to_s, :story_points => '1,2,3,5,8',
  :include_sat_and_sun => 'enabled', :story_follow_task_status => 'nil', :story_close_status_id => '0',
  :new_story_position => 'bottom', :timelog_from_taskboard => 'enabled')

Project.find_by(:identifier => 'rb-e2e')&.destroy
project = Project.create!(:name => 'E2E', :identifier => 'rb-e2e', :trackers => trackers,
                          :enabled_module_names => %w(issue_tracking backlogs time_tracking wiki))
sprint = RbSprint.create!(:project => project, :name => 'Sprint 1', :sprint_start_date => Date.today - 2, :effective_date => Date.today + 12)
create = lambda do |klass, attrs|
  klass.create!({ :project => project, :author => User.current, :priority => IssuePriority.default || IssuePriority.first }.merge(attrs))
end
%w(Alpha Beta Gamma).each { |s| create.call(RbStory, :tracker => story, :status => story.default_status, :subject => s, :story_points => 3) }
in_sprint = create.call(RbStory, :tracker => story, :status => story.default_status, :subject => 'Delta', :story_points => 5, :fixed_version_id => sprint.id)
create.call(RbTask, :tracker => task, :status => task.default_status, :subject => 'Task one', :parent_issue_id => in_sprint.id, :estimated_hours => 3)
puts "SPRINT=#{sprint.id}"
