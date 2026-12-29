require_relative '../test_helper'

class RbTaskboardTest < Redmine::IntegrationTest
  include RbTestSetup

  def setup
    setup_backlogs
    @sprint = create_sprint
    @story = create_story(:sprint => @sprint)
    @other = create_story(:subject => 'Other', :sprint => @sprint)
    @task = create_task(@story, :subject => 'T1')
    @task2 = create_task(@story, :subject => 'T2')
    log_user('jsmith', 'jsmith')
  end

  def data
    get "/rb/taskboards/#{@sprint.id}/data"
    assert_response :success
    json
  end

  def task_ids(story)
    data['stories'].find { |s| s['id'] == story.id }['tasks'].map { |t| t['id'] }
  end

  test 'updates the remaining hours of a task whose story left the sprint' do
    story = create_story(:subject => 'In backlog')
    task = create_task(story, :subject => 'T3')

    post "/rb/task/#{task.id}", :params => { :project_id => @project.id, :remaining_hours => '2' }
    assert_response :success
    assert_equal 2, task.reload.remaining_hours
    assert_equal 2, task.estimated_hours
  end

  test 'does not overwrite what someone else changed since the editor was opened' do
    update = lambda do |params|
      post "/rb/task/#{@task.id}", :params => params.merge(:project_id => @project.id)
    end
    @task.reload.update!(:subject => 'Theirs', :description => "one\r\ntwo")

    update.call(:subject => 'Mine', :original => { :subject => 'T1' })
    assert_response :conflict
    assert_includes json['errors'].first, 'Subject'
    assert_equal 'Theirs', @task.reload.subject

    # the browser sends LF, and a number may be written differently
    update.call(:description => 'three', :remaining_hours => '4', :original => { :description => "one\ntwo", :remaining_hours => @task.remaining_hours.to_i.to_s })
    assert_response :success
    assert_equal 'three', @task.reload.description

    get "/rb/story/item/#{@task.id}", :params => { :project_id => @project.id }
    assert_equal 'Theirs', json['item']['subject']
  end

  test 'checks stories and sprints in the same way' do
    post "/rb/story/update/#{@story.id}", :params => { :project_id => @project.id, :story_points => '5', :original => { :story_points => '8' } }
    assert_response :conflict
    assert_equal 3, @story.reload.story_points

    get "/rb/sprint/#{@sprint.id}"
    assert_equal @sprint.name, json['sprint']['name']
    put "/rb/sprint/#{@sprint.id}/update", :params => { :name => 'New name', :original => { :name => 'Old name' } }
    assert_response :conflict
    put "/rb/sprint/#{@sprint.id}/update", :params => { :name => 'New name', :original => { :name => @sprint.name } }
    assert_response :success
  end

  test 'page and data' do
    get "/rb/taskboards/#{@sprint.id}"
    assert_response :success
    assert_select '#rbx-root[data-view=taskboard]'
    assert_equal [@task.id, @task2.id], task_ids(@story)
    assert_no_match(/translation[_ ]missing/i, response.body)
  end

  test 'warns when the task tracker is not ready' do
    assert_equal [], data['warnings']

    tracker = Tracker.find(RbTask.tracker)
    WorkflowTransition.where(:tracker_id => tracker.id).delete_all
    @project.trackers.delete(tracker)
    assert_equal 2, data['warnings'].size
  end

  test 'says why the board cannot be shown when the task tracker was deleted' do
    Setting.plugin_redmine_backlogs_ember = Setting.plugin_redmine_backlogs_ember.merge('task_tracker' => '999999')
    get "/rb/taskboards/#{@sprint.id}/data"
    assert_response :unprocessable_content
    assert_match(/task tracker no longer exists/, json['errors'].first)
  end

  test 'the task dialog fields are saved to the task and to a time entry' do
    Setting.plugin_redmine_backlogs_ember = Setting.plugin_redmine_backlogs_ember.merge('timelog_from_taskboard' => 'enabled')
    Role.find(1).add_permission!(:log_time)
    assert_difference 'TimeEntry.count' do
      put "/rb/task/#{@task.id}", :params => { :project_id => @project.id, :subject => 'S', :description => 'D', :assigned_to_id => '2',
                                              :remaining_hours => '4', :time_entry_hours => '1.5', :time_entry_comments => 'C',
                                              :time_entry_spent_on => '2026-01-02' }
    end
    assert_response :success
    @task.reload
    assert_equal ['S', 'D', 2, 4.0], [@task.subject, @task.description, @task.assigned_to_id, @task.remaining_hours]
    entry = TimeEntry.order(:id).last
    assert_equal [@task.id, 1.5, 'C', Date.new(2026, 1, 2), 2], [entry.issue_id, entry.hours, entry.comments, entry.spent_on, entry.user_id]
  end

  test 'current sprint redirect' do
    get "/rb/projects/#{@project.identifier}/taskboard"
    assert_redirected_to "/rb/taskboards/#{@sprint.id}"
  end

  test 'board menu opens the next sprint when none is running' do
    @sprint.update!(:sprint_start_date => Date.today + 3, :effective_date => Date.today + 10)
    create_sprint(:name => 'Later', :start => Date.today + 20, :finish => Date.today + 30)
    get "/rb/projects/#{@project.identifier}/taskboard"
    assert_redirected_to "/rb/taskboards/#{@sprint.id}"
    get "/rb/taskboards/#{@sprint.id}"
    assert_select '#main-menu a.rb-taskboards.selected'
  end

  test 'board menu is hidden without an open sprint' do
    Version.where(:project_id => @project.id).update_all(:status => 'closed')
    get "/projects/#{@project.identifier}"
    assert_select '#main-menu a.rb-taskboards', 0
  end

  test 'board menu lists the open sprints when there are several' do
    Version.where(:project_id => @project.id).where.not(:id => @sprint.id).update_all(:status => 'closed')
    get "/projects/#{@project.identifier}"
    assert_select '#main-menu a.rb-taskboards + ul.menu-children', 0

    later = create_sprint(:name => 'Later', :start => Date.today + 20, :finish => Date.today + 30)
    get "/projects/#{@project.identifier}"
    assert_select '#main-menu a.rb-taskboards + ul.menu-children a', 2
    assert_select '#main-menu ul.menu-children a[href=?]', "/rb/taskboards/#{later.id}", :text => /Later/
  end

  test 'the story is completed when all its tasks are closed' do
    closed = IssueStatus.where(:is_closed => true).first
    Setting.plugin_redmine_backlogs_ember = Setting.plugin_redmine_backlogs_ember.merge(
      'story_follow_task_status' => 'close', 'story_close_status_id' => closed.id.to_s)

    put "/rb/task/#{@task.id}", :params => { :project_id => @project.id, :status_id => closed.id }
    assert_not @story.reload.closed?
    put "/rb/task/#{@task2.id}", :params => { :project_id => @project.id, :status_id => closed.id }
    assert_equal closed.id, @story.reload.status_id
  end

  test 'create task' do
    assert_difference 'RbTask.count' do
      post '/rb/task', :params => { :project_id => @project.id, :parent_issue_id => @story.id, :subject => 'N', :remaining_hours => '2' }
    end
    assert_response :success
    assert_equal @story.id, json['item']['parent_id']
    assert_equal @sprint.id, json['item']['fixed_version_id']
  end

  test 'create task needs parent and permission' do
    post '/rb/task', :params => { :project_id => @project.id, :subject => 'N' }
    assert_response :unprocessable_content
    @manager.remove_permission!(:create_tasks)
    post '/rb/task', :params => { :project_id => @project.id, :parent_issue_id => @story.id, :subject => 'N' }
    assert_response :forbidden
  end

  test 'change status, reorder and move to another story' do
    status = @task.new_statuses_allowed_to(@user).find { |s| s.id != @task.status_id }
    put "/rb/task/#{@task.id}", :params => { :project_id => @project.id, :status_id => status.id }
    assert_response :success
    assert_equal status.id, @task.reload.status_id

    put "/rb/task/#{@task2.id}", :params => { :project_id => @project.id, :next => @task.id }
    assert_response :success
    assert_equal [@task2.id, @task.id], task_ids(@story)

    put "/rb/task/#{@task2.id}", :params => { :project_id => @project.id, :parent_issue_id => @other.id, :next => '' }
    assert_response :success
    assert_equal [@task2.id], task_ids(@other)
    assert_equal [@task.id], task_ids(@story)
  end

  test 'status forbidden by workflow is rejected' do
    @user.update_columns(:admin => false)
    WorkflowTransition.where(:tracker_id => 3).delete_all
    status = IssueStatus.where.not(:id => @task.status_id).first
    put "/rb/task/#{@task.id}", :params => { :project_id => @project.id, :status_id => status.id }
    assert_response :unprocessable_content
    assert_not_equal status.id, @task.reload.status_id
  end

  test 'log time and remaining hours' do
    assert_difference 'TimeEntry.count' do
      put "/rb/task/#{@task.id}", :params => { :project_id => @project.id, :remaining_hours => '1,5',
                                               :time_entry_hours => '2', :time_entry_comments => 'work' }
    end
    assert_response :success
    assert_equal 1.5, @task.reload.remaining_hours
    assert_equal 1.5, @story.reload.remaining_hours - @task2.reload.remaining_hours
  end

  test 'remaining hours permission alone cannot change other fields' do
    @manager.remove_permission!(:update_tasks)
    put "/rb/task/#{@task.id}", :params => { :project_id => @project.id, :remaining_hours => '1', :subject => 'no' }
    assert_response :success
    assert_equal 'T1', @task.reload.subject
    assert_equal 1.0, @task.remaining_hours
  end

  test 'story color follows the tracker setting' do
    get "/rb/taskboards/#{@sprint.id}/data"
    assert_equal Backlogs.tracker_color(@story.tracker_id), json['stories'].first['tracker_color']

    Setting.plugin_redmine_backlogs_ember = Setting.plugin_redmine_backlogs_ember.merge('tracker_colors' => { @story.tracker_id.to_s => '#123456' })
    get "/rb/taskboards/#{@sprint.id}/data"
    assert_equal '#123456', json['stories'].first['tracker_color']

    Setting.plugin_redmine_backlogs_ember = Setting.plugin_redmine_backlogs_ember.merge('tracker_colors' => { @story.tracker_id.to_s => 'red;x' })
    assert_equal Backlogs::TRACKER_COLORS[@story.tracker_id % 8], Backlogs.tracker_color(@story.tracker_id)
  end

  test 'ticket tooltip shows details only for visible issues' do
    [@story, @task].each do |issue|
      get "/rb/story/tooltip/#{issue.id}", :params => { :project_id => @project.id }
      assert_response :success
      assert_includes response.body, ERB::Util.html_escape(issue.subject)
    end

    get '/rb/story/tooltip/999999', :params => { :project_id => @project.id }
    assert_response :not_found
  end

  test 'task endpoint cannot edit a story' do
    put "/rb/task/#{@story.id}", :params => { :project_id => @project.id, :subject => 'no' }
    assert_response :not_found
    assert_not_equal 'no', @story.reload.subject
  end

  test 'tasks follow their story to another sprint and back to the backlog' do
    other = create_sprint(:name => 'Next', :start => Date.today + 20, :finish => Date.today + 30)
    put "/rb/story/update/#{@story.id}", :params => { :project_id => @project.id, :fixed_version_id => other.id }
    assert_response :success
    assert_equal other.id, @task.reload.fixed_version_id
    put "/rb/story/update/#{@story.id}", :params => { :project_id => @project.id, :fixed_version_id => '' }
    assert_nil @task.reload.fixed_version_id
  end

  test 'subproject stories stay out of the parent backlog, even with old sharing data' do
    child = @project.children.visible.first
    child.trackers = @project.trackers
    child.enable_module!(:backlogs)
    theirs = RbStory.create!(:project => child, :author => User.find(2), :tracker_id => @story.tracker_id,
                             :priority => IssuePriority.first, :subject => 'Child story')
    Setting.plugin_redmine_backlogs_ember = Setting.plugin_redmine_backlogs_ember.merge('sharing_enabled' => 'enabled')
    get "/rb/master_backlog/#{@project.identifier}/data"
    assert_response :success
    assert_not_includes json['backlogs']['product']['stories'].map { |x| x['id'] }, theirs.id
  end
end
