# Redmine のルートで実行する: bin/rails redmine:plugins:test PLUGIN=redmine_backlogs
require File.join(ENV['REDMINE_ROOT'] || Dir.pwd, 'test', 'test_helper')

module RbTestSetup
  STORY_TRACKER = 2
  TASK_TRACKER = 3

  def setup_backlogs
    # テスト DB は schema.rb から作られるため plugin の schema_migrations が残らない
    Backlogs.stubs(:migrated?).returns(true)
    Setting.plugin_redmine_backlogs = ActiveSupport::HashWithIndifferentAccess.new(
      :story_trackers => [STORY_TRACKER.to_s], :task_tracker => TASK_TRACKER.to_s,
      :story_points => '1,2,3,5,8', :card_spec => nil, :include_sat_and_sun => 'enabled',
      :story_follow_task_status => 'nil', :story_close_status_id => '0',
      :new_story_position => 'bottom', :timelog_from_taskboard => 'enabled')
    @project = Project.find(1)
    @project.enable_module!(:backlogs)
    @project.trackers = Tracker.where(:id => [1, STORY_TRACKER, TASK_TRACKER]).to_a
    @manager = Role.find(1)
    @manager.add_permission!(:manage_subtasks, :log_time, :edit_time_entries)
    @manager.add_permission!(*Redmine::AccessControl.modules_permissions(['backlogs'])
                                .select { |p| p.project_module == :backlogs }.map(&:name))
    @user = User.find(2)
    # フィクスチャのチケットがバックログに混ざらないようにする
    Issue.where(:tracker_id => STORY_TRACKER).update_all(:tracker_id => 1)
    User.current = @user
  end

  def create_sprint(name: 'Sprint A', start: Date.today - 3, finish: Date.today + 10, **attrs)
    RbSprint.create!({ :project => @project, :name => name, :sprint_start_date => start,
                       :effective_date => finish }.merge(attrs))
  end

  def create_story(subject: 'Story', sprint: nil, points: 3, **attrs)
    RbStory.create!({ :project => @project, :tracker_id => STORY_TRACKER, :subject => subject,
                      :author => @user, :priority => IssuePriority.first,
                      :status => Tracker.find(STORY_TRACKER).default_status,
                      :fixed_version_id => sprint&.id, :story_points => points }.merge(attrs))
  end

  def create_task(story, subject: 'Task', **attrs)
    RbTask.create!({ :project => story.project, :tracker_id => TASK_TRACKER, :subject => subject,
                     :author => @user, :priority => IssuePriority.first,
                     :status => Tracker.find(TASK_TRACKER).default_status,
                     :parent_issue_id => story.id, :estimated_hours => 4 }.merge(attrs))
  end

  def json
    ActiveSupport::JSON.decode(response.body)
  end
end
