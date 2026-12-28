require_relative '../test_helper'

class RbMasterBacklogTest < Redmine::IntegrationTest
  include RbTestSetup

  def setup
    setup_backlogs
    @sprint = create_sprint
    @first = create_story(:subject => 'First')
    @second = create_story(:subject => 'Second')
    log_user('jsmith', 'jsmith')
  end

  def data
    get "/rb/master_backlog/#{@project.identifier}/data"
    assert_response :success
    json
  end

  def product_ids
    data['backlogs']['product']['stories'].map { |s| s['id'] }
  end

  test 'page renders the mount point and assets' do
    get "/rb/master_backlog/#{@project.identifier}"
    assert_response :success
    assert_select '#rbx-root[data-view=backlog]'
    assert_select 'script[src*=?]', 'plugin_assets/redmine_backlogs_ember/redmine_backlogs_ember'
    assert_select 'link[href*=?]', 'plugin_assets/redmine_backlogs_ember/redmine_backlogs_ember'
  end

  test 'data lists backlogs without missing translations' do
    body = data
    assert_equal [@first.id, @second.id], body['backlogs']['product']['stories'].map { |s| s['id'] }
    assert_includes body['backlogs']['sprints'].map { |s| s['id'] }, @sprint.id
    assert body['backlogs']['sprints'].find { |s| s['id'] == @sprint.id }['accepts_stories']
    assert_no_match(/translation[_ ]missing/i, response.body)
  end

  test 'data leaves out descriptions and allowed statuses, which are fetched per story' do
    assert(data['backlogs']['product']['stories'].none? { |s| s.key?('allowed_status_ids') || s.key?('description') })

    get "/rb/story/statuses/#{@first.id}", :params => { :project_id => @project.id }
    assert_response :success
    expected = @first.new_statuses_allowed_to(@user).map(&:id) | [@first.status_id]
    assert_equal expected.sort, json['allowed_status_ids'].sort

    @manager.remove_permission!(:update_stories)
    get "/rb/story/statuses/#{@first.id}", :params => { :project_id => @project.id }
    assert_response :forbidden
  end

  test 'data needs permission' do
    @manager.remove_permission!(:view_master_backlog)
    get "/rb/master_backlog/#{@project.identifier}/data"
    assert_response :forbidden
  end

  test 'data tells which tracker a new story starts with' do
    Setting.plugin_redmine_backlogs_ember = Setting.plugin_redmine_backlogs_ember.merge('default_story_tracker' => STORY_TRACKER.to_s)
    assert_equal STORY_TRACKER, data['default_tracker_id']
  end

  test 'create story' do
    assert_difference 'RbStory.count' do
      post '/rb/story/create', :params => { :project_id => @project.identifier, :subject => 'New', :tracker_id => 2,
                                            :fixed_version_id => @sprint.id, :story_points => 5 }
    end
    assert_response :success
    assert_equal @sprint.id, json['item']['fixed_version_id']
    assert_equal 5.0, json['item']['story_points']
  end

  test 'create story rejects a non story tracker and a blank subject' do
    post '/rb/story/create', :params => { :project_id => @project.identifier, :subject => 'x', :tracker_id => 1 }
    assert_response :unprocessable_content
    post '/rb/story/create', :params => { :project_id => @project.identifier, :subject => '', :tracker_id => 2 }
    assert_response :unprocessable_content
    assert json['errors'].any?
  end

  test 'reorder stories in both directions and keep other attributes' do
    put "/rb/story/update/#{@second.id}", :params => { :project_id => @project.id, :next_id => @first.id }
    assert_response :success
    assert_equal [@second.id, @first.id], product_ids
    put "/rb/story/update/#{@second.id}", :params => { :project_id => @project.id, :prev_id => @first.id }
    assert_equal [@first.id, @second.id], product_ids
  end

  test 'move story to a sprint and back' do
    put "/rb/story/update/#{@first.id}", :params => { :project_id => @project.id, :fixed_version_id => @sprint.id, :release_id => '' }
    assert_response :success
    assert_equal @sprint.id, @first.reload.fixed_version_id
    put "/rb/story/update/#{@first.id}", :params => { :project_id => @project.id, :fixed_version_id => '' }
    assert_nil @first.reload.fixed_version_id
  end

  test 'update is refused without permission' do
    @manager.remove_permission!(:update_stories)
    put "/rb/story/update/#{@first.id}", :params => { :project_id => @project.id, :subject => 'no' }
    assert_response :forbidden
    assert_equal 'First', @first.reload.subject
  end

  test 'story of another project cannot be edited through this project' do
    other = Issue.find(4)
    other.update_columns(:tracker_id => 2)
    Project.find(other.project_id).update_columns(:is_public => false)
    Member.where(:user_id => 2, :project_id => other.project_id).destroy_all
    put "/rb/story/update/#{other.id}", :params => { :project_id => @project.id, :subject => 'hijack' }
    assert_response :forbidden
    assert_not_equal 'hijack', other.reload.subject
  end

  test 'csrf token is required for writes' do
    ActionController::Base.allow_forgery_protection = true
    put "/rb/story/update/#{@first.id}", :params => { :project_id => @project.id, :subject => 'csrf' }
    assert_response :unprocessable_content
    assert_equal 'First', @first.reload.subject
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test 'create and update sprint' do
    post '/rb/sprint/create', :params => { :project_id => @project.identifier, :name => 'S2',
                                           :sprint_start_date => Date.today, :effective_date => Date.today + 7 }
    assert_response :success
    id = json['sprint']['id']
    put "/rb/sprint/#{id}/update", :params => { :name => 'S2 renamed' }
    assert_equal 'S2 renamed', Version.find(id).name
    put "/rb/sprint/#{id}/update", :params => { :effective_date => Date.today - 30 }
    assert_response :unprocessable_content
  end

  test 'close sprint needs closed stories, then lists it as closed' do
    RbStory.find(@first.id).update!(:fixed_version_id => @sprint.id)
    post "/rb/sprint/#{@sprint.id}/close"
    assert_response :unprocessable_content
    RbStory.find(@first.id).update!(:status => IssueStatus.where(:is_closed => true).first)
    post "/rb/sprint/#{@sprint.id}/close"
    assert_response :success
    assert_equal 'closed', @sprint.reload.status
    get "/rb/master_backlog/#{@project.identifier}/closed_sprints"
    assert_includes json['sprints'].map { |b| b['id'] }, @sprint.id
    assert_not json['more']
  end

  test 'closed sprints come ten at a time, newest first to be included' do
    ids = (1..12).map do |i|
      RbSprint.create!(:project => @project, :name => "Old #{i}", :status => 'closed',
                       :sprint_start_date => Date.new(2020, i, 1), :effective_date => Date.new(2020, i, 14)).id
    end
    get "/rb/master_backlog/#{@project.identifier}/closed_sprints"
    assert_equal ids.last(10).sort, json['sprints'].map { |b| b['id'] }.sort
    assert json['more']
    get "/rb/master_backlog/#{@project.identifier}/closed_sprints", :params => { :limit => 20 }
    assert_empty ids - json['sprints'].map { |b| b['id'] }
    assert_not json['more']
  end

  test 'reset sprint is not reachable by GET' do
    get "/rb/sprint/#{@sprint.id}/reset"
    assert_response :not_found
  end

  test 'reset sprint' do
    story = create_story(:sprint => @sprint, :status => IssueStatus.where(:is_closed => true).first)
    story = RbStory.find(story.id)
    story.init_journal(@user)
    story.update!(:subject => 'changed')
    post "/rb/sprint/#{@sprint.id}/reset"
    assert_response :success
    assert_equal Tracker.find(3).default_status_id, story.reload.status_id
  end

  test 'the release page shows the velocity of past sprints' do
    past = create_sprint(:name => 'Past', :start => Date.today - 20, :finish => Date.today - 10)
    closed = IssueStatus.where(:is_closed => true).first
    create_story(:sprint => past, :points => 5, :status => closed)
    create_story(:sprint => past, :points => 8, :subject => 'unfinished')
    release = RbRelease.create!(:project => @project, :name => 'R1', :release_start_date => Date.today,
                                :release_end_date => Date.today + 30)
    get "/rb/release/#{release.id}"
    assert_response :success
    assert_select '.rb-actual-velocity', :text => /5\.0/
    assert_select 'th', :text => 'Subject'
    assert_select 'h3', :text => 'Release backlog'
    assert_no_match(/translation[_ ]missing/i, response.body)
  end

  test 'release backlog, inline release update and story release' do
    release = RbRelease.create!(:project => @project, :name => 'R1', :release_start_date => Date.today,
                                :release_end_date => Date.today + 30)
    put "/rb/story/update/#{@first.id}", :params => { :project_id => @project.id, :release_id => release.id }
    assert_response :success
    assert_equal [@first.id], data['backlogs']['releases'][0]['stories'].map { |s| s['id'] }
    put "/rb/release/#{release.id}/update", :params => { :name => 'R1b' }
    assert_response :success
    assert_equal 'R1b', release.reload.name
  end

  test 'every label the screens use is provided' do
    used = Dir[File.expand_path('../../frontend/src/*.tsx', __dir__)]
             .reject { |f| f.end_with?('.test.tsx') }
             .flat_map { |f| File.read(f).scan(/\blabels\.([a-z_]+)/).flatten }.uniq
    assert used.any?
    assert_equal [], used.map(&:to_sym) - RbJsonHelper::LABELS.keys
  end

  test 'sprint description is saved and returned' do
    put "/rb/sprint/#{@sprint.id}/update", :params => { :description => "goal\nsecond line" }
    assert_response :success
    assert_equal "goal\nsecond line", data['backlogs']['sprints'].find { |b| b['id'] == @sprint.id }['sprint']['description']
  end

  test 'close completed sprints needs permission and leaves running ones open' do
    past = create_sprint(:name => 'Past', :start => Date.today - 20, :finish => Date.today - 10)
    @manager.remove_permission!(:manage_versions)
    put "/rb/sprints/#{@project.identifier}/close_completed"
    assert_response :forbidden
    assert_equal 'open', past.reload.status

    @manager.add_permission!(:manage_versions)
    put "/rb/sprints/#{@project.identifier}/close_completed"
    assert_response :success
    assert_equal 'closed', past.reload.status
    assert_equal 'open', @sprint.reload.status
  end
end
