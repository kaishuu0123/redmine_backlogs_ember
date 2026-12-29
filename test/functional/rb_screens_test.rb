require_relative '../test_helper'

class RbScreensTest < Redmine::IntegrationTest
  include RbTestSetup

  def setup
    setup_backlogs
    @sprint = create_sprint
    @story = create_story(:sprint => @sprint)
    @task = create_task(@story)
    @release = RbRelease.create!(:project => @project, :name => 'R1', :release_start_date => Date.today,
                                 :release_end_date => Date.today + 30)
    @story.reload.update!(:release_id => @release.id)
    log_user('jsmith', 'jsmith')
  end

  def assert_page(path)
    get path
    assert_response :success, path
    assert_nil response.body[/.{0,150}(translation[_ ]missing|Backlogs error).{0,200}/im], path
  end

  test 'releases screens' do
    assert_page "/rb/releases/#{@project.identifier}"
    assert_page "/rb/release/#{@release.id}"
    assert_page "/rb/release/#{@release.id}/edit"
    assert_page "/rb/release/#{@project.identifier}/new"
    assert_difference 'RbRelease.count' do
      post "/rb/release/#{@project.identifier}/new", :params => { :release => {
        :name => 'R2', :release_start_date => Date.today, :release_end_date => Date.today + 5, :status => 'open', :sharing => 'none' } }
    end
    post "/rb/release/#{@release.id}/edit", :params => { :release => { :name => 'Renamed' } }
    assert_equal 'Renamed', @release.reload.name
    assert_difference 'RbRelease.count', -1 do
      delete "/rb/release/#{@release.id}"
    end
  end

  test 'release dates in the wrong order are rejected with a readable message' do
    message = I18n.t(:error_release_end_after_start, :locale => :en)
    dates = { :release_start_date => Date.today, :release_end_date => Date.today - 1 }
    assert_no_difference 'RbRelease.count' do
      post "/rb/release/#{@project.identifier}/new", :params => { :release => dates.merge(:name => 'Bad', :status => 'open') }
    end
    assert_select '#errorExplanation li', :text => message
    post "/rb/release/#{@release.id}/edit", :params => { :release => dates }
    assert_select '#errorExplanation li', :text => message
  end

  test 'logging time updates the remaining hours only with the permission' do
    entry = { :hours => '1', :activity_id => TimeEntryActivity.first.id }
    post "/issues/#{@task.id}/time_entries", :params => { :time_entry => entry, :remaining_hours => '1,5' }
    assert_response :redirect
    assert_equal 1.5, @task.reload.remaining_hours

    @manager.remove_permission!(:update_remaining_hours)
    assert_page "/issues/#{@task.id}/time_entries/new"
    assert_select 'input#remaining_hours', 0
    assert_difference 'TimeEntry.count' do
      post "/issues/#{@task.id}/time_entries", :params => { :time_entry => entry, :remaining_hours => '9' }
    end
    assert_equal 1.5, @task.reload.remaining_hours
  end

  test 'release multiview screens' do
    assert_page "/rb/releases_multiview/#{@project.identifier}/new"
    post "/rb/releases_multiview/#{@project.identifier}/new", :params => { :release_multiview => { :name => 'M', :release_ids => ['', @release.id.to_s] } }
    view = RbReleaseMultiview.last
    assert_equal [@release.id], view.release_ids
    assert_page "/rb/releases_multiview/#{view.id}"
    assert_page "/rb/releases_multiview/#{view.id}/edit"
    assert_page "/rb/releases/#{@project.identifier}"
    delete "/rb/releases_multiview/#{view.id}"
    assert_nil RbReleaseMultiview.find_by_id(view.id)
  end

  test 'roadmap shows velocity and story points' do
    past = create_sprint(:name => 'Past', :start => Date.today - 20, :finish => Date.today - 10)
    create_story(:sprint => past, :points => 5)
    sprint = create_sprint(:name => 'Now')
    create_story(:sprint => sprint, :points => 3)
    assert_page "/projects/#{@project.identifier}/roadmap"
    assert_select '#sidebar .rb-velocity li', :text => /Past/
    assert_select '.rb-version-points', :text => /3/

    @manager.remove_permission!(:view_master_backlog)
    get "/projects/#{@project.identifier}/roadmap"
    assert_select '.rb-velocity', 0
  end

  test 'plugin settings' do
    reset!
    log_user('admin', 'admin')
    assert_page '/settings/plugin/redmine_backlogs_ember'
    radios = css_select('input[type=radio][name^="settings["]')
    assert radios.any?
    assert_equal radios.size, css_select('label.inline input[type=radio]').size
    assert_select 'label[for=settings_show_priority]'
  end

  test 'issue screens with hooks' do
    [@story, @task].each do |issue|
      assert_page "/issues/#{issue.id}"
      assert_select '#backlogs_view_issues_sidebar'
      assert_page "/issues/#{issue.id}/edit"
    end
    assert_page "/projects/#{@project.identifier}/issues/new"
    assert_page "/projects/#{@project.identifier}/issues/new?copy_from=#{@story.id}"
    assert_page "/projects/#{@project.identifier}/issues"
    assert_page "/issues/context_menu?ids[]=#{@story.id}"
    assert_page "/issues/bulk_edit?ids[]=#{@story.id}&ids[]=#{@task.id}"
    assert_page "/time_entries/new?issue_id=#{@task.id}"
  end

  test 'issue api output includes story points' do
    Setting.rest_api_enabled = '1'
    get "/issues/#{@story.id}.json", :headers => credentials('jsmith')
    assert_equal 3.0, json['issue']['story_points']
    get "/issues/#{@story.id}.xml", :headers => credentials('jsmith')
    assert_select 'issue story_points', '3.0'
  end

  test 'issue filters and columns' do
    assert_page "/projects/#{@project.identifier}/issues?set_filter=1&f[]=release_id&op[release_id]=%3D&v[release_id][]=#{@release.id}&f[]=backlogs_issue_type&op[backlogs_issue_type]=%3D&v[backlogs_issue_type][]=story&c[]=story_points&c[]=release&c[]=position&group_by=release&sort=position"
    assert_select "tr#issue-#{@story.id}"
  end

  test 'a saved filter for the removed impediment type matches nothing' do
    assert_page "/projects/#{@project.identifier}/issues?set_filter=1&f[]=backlogs_issue_type&op[backlogs_issue_type]=%3D&v[backlogs_issue_type][]=impediment"
    assert_select 'tr.issue', 0
  end

  test 'queries redirect to the issue list' do
    ["/rb/issues/backlog/product/#{@project.identifier}", "/rb/issues/backlog/sprint/#{@sprint.id}"].each do |path|
      get path
      assert_response :redirect, path
      follow_redirect!
      assert_response :success, path
    end
  end

  test 'version page has no sprint wiki link' do
    @project.enable_module!(:wiki)
    assert_page "/versions/#{@sprint.id}"
    assert_select 'a.rb-edit-sprint-wiki', 0
  end

  test 'my page block and account preference' do
    @user.pref[:my_page_layout] = { 'left' => ['backlogs_sprints'] }
    @user.pref.save!
    assert_page '/my/page'
    assert_select 'a[href=?]', "/rb/taskboards/#{@sprint.id}"
    put '/my/account', :params => { :user => { :firstname => 'John' }, :backlogs => { :task_color => '#ff0000' } }
    assert_equal '#FF0000', User.find(2).backlogs_preference[:task_color]
    assert_page '/my/account'
  end

  test 'calendar' do
    Setting.rest_api_enabled = '1'
    get "/rb/calendar/#{@user.api_key}/#{@project.identifier}.ics"
    assert_response :success
    assert_includes response.body, 'BEGIN:VCALENDAR'
  end

  test 'assets are served' do
    %w(javascripts/redmine_backlogs_ember.js stylesheets/redmine_backlogs_ember.css).each do |file|
      asset = Rails.application.assets.load_path.find("plugin_assets/redmine_backlogs_ember/#{File.basename(file)}")
      assert asset, file
    end
  end
end
