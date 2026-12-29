require_relative '../test_helper'

# 利用者ごとに画面と操作を叩いて、権限どおりに拒まれることと、エラーにならないことを確かめる
class RbPermissionsTest < Redmine::IntegrationTest
  include RbTestSetup

  PASSWORD = 'password123'.freeze

  def setup
    setup_backlogs
    @sprint = create_sprint
    @story = create_story(:sprint => @sprint)
    @task = create_task(@story)
    @release = RbRelease.create!(:project => @project, :name => 'R1', :release_start_date => Date.today, :release_end_date => Date.today + 30)
    @story.reload.update!(:release_id => @release.id)
    @multiview = RbReleaseMultiview.create!(:project => @project, :name => 'M', :release_ids => [@release.id])

    member('viewer', [:view_issues, :view_master_backlog, :view_taskboards, :view_releases])
    member('plain', [:view_issues, :add_issues, :edit_issues, :log_time])
    create_user('outsider')
  end

  def create_user(login)
    User.generate!(:login => login, :password => PASSWORD, :password_confirmation => PASSWORD)
  end

  def member(login, permissions)
    create_user(login).tap { |user| User.add_to_project(user, @project, Role.generate!(:permissions => permissions)) }
  end

  # nil は未ログイン
  def as(login)
    reset!
    log_user(login, login == 'jsmith' || login == 'admin' ? login : PASSWORD) if login
  end

  def screens
    p = @project.identifier
    [
      "/rb/master_backlog/#{p}", "/rb/master_backlog/#{p}/data", "/rb/master_backlog/#{p}/closed_sprints",
      "/rb/taskboards/#{@sprint.id}", "/rb/taskboards/#{@sprint.id}/data", "/rb/projects/#{p}/taskboard",
      "/rb/releases/#{p}", "/rb/release/#{@release.id}", "/rb/release/#{p}/new", "/rb/release/#{@release.id}/edit",
      "/rb/releases_multiview/#{p}/new", "/rb/releases_multiview/#{@multiview.id}", "/rb/releases_multiview/#{@multiview.id}/edit",
      "/rb/story/tooltip/#{@story.id}?project_id=#{p}", "/rb/story/statuses/#{@story.id}?project_id=#{p}",
      '/my/page', '/my/account', "/projects/#{p}/roadmap", "/versions/#{@sprint.id}", "/projects/#{p}/issues",
      "/issues/#{@story.id}", "/issues/#{@task.id}", "/issues/#{@story.id}/edit", "/issues/#{@task.id}/edit",
      "/projects/#{p}/issues/new", "/projects/#{p}/issues/#{@story.id}/copy",
      "/issues/context_menu?ids[]=#{@story.id}", "/issues/bulk_edit?ids[]=#{@story.id}&ids[]=#{@task.id}",
      "/issues/#{@task.id}/time_entries/new"
    ]
  end

  def assert_no_server_error(path)
    get path
    assert_operator response.status, :<, 500, path
    assert_no_match(/Backlogs error/, response.body, path) if response.successful?
  end

  test 'no screen fails for any kind of user, in any project setting' do
    check = lambda do
      [nil, 'outsider', 'plain', 'viewer', 'jsmith', 'admin'].each do |login|
        as(login)
        screens.each { |path| assert_no_server_error(path) }
      end
    end

    check.call
    @project.update!(:is_public => false)
    check.call
    @project.disable_module!(:backlogs)
    check.call
    @project.enable_module!(:backlogs)
    @project.trackers = Tracker.where(:id => 1).to_a
    check.call
    Setting.plugin_redmine_backlogs_ember = {}
    check.call
  end

  test 'users without the permission cannot change anything' do
    p = @project.identifier
    writes = [
      [:post, '/rb/story/create', { :project_id => p, :subject => 'x', :tracker_id => RbTestSetup::STORY_TRACKER }],
      [:put, "/rb/story/update/#{@story.id}", { :project_id => p, :subject => 'changed' }],
      [:post, '/rb/task', { :project_id => p, :subject => 'x', :parent_issue_id => @story.id }],
      [:put, "/rb/task/#{@task.id}", { :project_id => p, :subject => 'changed', :remaining_hours => '9' }],
      [:post, '/rb/sprint/create', { :project_id => p, :name => 'x' }],
      [:put, "/rb/sprint/#{@sprint.id}/update", { :name => 'changed' }],
      [:put, "/rb/sprint/#{@sprint.id}/close", {}],
      [:put, "/rb/sprint/#{@sprint.id}/reset", {}],
      [:put, "/rb/sprints/#{p}/close_completed", {}],
      [:post, "/rb/release/#{p}/new", { :release => { :name => 'x' } }],
      [:put, "/rb/release/#{@release.id}/update", { :name => 'changed' }],
      [:post, "/rb/releases_multiview/#{p}/new", { :release_multiview => { :name => 'x' } }],
      [:delete, "/rb/release/#{@release.id}", {}],
      [:delete, "/rb/releases_multiview/#{@multiview.id}", {}]
    ]
    state = lambda do
      [Issue.order(:id).pluck(:subject, :status_id), Version.order(:id).pluck(:name, :status),
       RbRelease.order(:id).pluck(:name), RbReleaseMultiview.count]
    end

    [nil, 'outsider', 'plain', 'viewer'].each do |login|
      as(login)
      writes.each do |verb, path, params|
        before = state.call
        public_send(verb, path, :params => params)
        assert_includes [302, 401, 403], response.status, "#{login} #{verb} #{path}"
        assert_equal before, state.call, "#{login} #{verb} #{path}"
      end
    end
  end

  test 'tasks of a story the user cannot see are not copied' do
    Setting.cross_project_subtasks = 'system'
    other = Project.find(2)
    other.enable_module!(:backlogs)
    other.update!(:is_public => false)
    other.trackers = @project.trackers
    admin = User.find(1)
    secret = create_story(:subject => 'secret', :project => other, :author => admin)
    create_task(secret, :subject => 'secret task', :author => admin)

    as('plain')
    assert_no_difference "Issue.where(:subject => 'secret task').count" do
      post "/projects/#{@project.identifier}/issues", :params => {
        :issue => { :tracker_id => RbTestSetup::STORY_TRACKER, :subject => 'mine', :priority_id => IssuePriority.first.id },
        :copy_tasks => "all:#{secret.id}"
      }
    end
    assert_response :redirect
  end

  test 'the issue API accepts a callback parameter with JSONP off and on' do
    Setting.rest_api_enabled = '1'
    headers = { 'X-Redmine-API-Key' => User.find(2).api_key }

    get '/issues.json?callback=cb', :headers => headers
    assert_response :success
    assert_kind_of Array, JSON.parse(response.body)['issues']

    with_settings :jsonp_enabled => '1' do
      get "/issues/#{@story.id}.json?callback=cb", :headers => headers
      assert_response :success
      assert_equal 3.0, JSON.parse(response.body[/\Acb\((.*)\)\z/m, 1])['issue']['story_points']
    end
  end
end
