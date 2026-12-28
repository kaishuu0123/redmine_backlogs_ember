class RbMasterBacklogsController < RbApplicationController
  include RbCommonHelper

  def show
  end

  def data
    sprints = RbStory.backlogs_by_sprint(@project, @project.open_sprints).map { |b|
      sprint_backlog_json(b)
    }
    releases = RbStory.backlogs_by_release(@project, @project.open_releases_by_date).map { |b|
      release = b[:release]
      stories = rb_preload(b[:stories].to_a)
      {
        :kind => 'release', :id => release.id, :release => rb_release_json(release),
        :stories => stories.map { |s| rb_issue_json(s, :list => true) },
        :accepts_stories => true,
        :can_add_story => true,
        :editable => User.current.allowed_to?(:modify_releases, release.project),
        :links => [link(:label_release, rbx_path('release', release.id))]
      }
    }
    product = {
      :kind => 'product', :id => nil,
      :stories => rb_preload(RbStory.product_backlog(@project).to_a).map { |s| rb_issue_json(s, :list => true) },
      :accepts_stories => true,
      :can_add_story => true,
      :links => product_links
    }

    story_trackers = RbStory.trackers(:type => :trackers)
    render :json => {
      :project => { :id => @project.id, :identifier => @project.identifier, :name => @project.name,
                    :tracker_ids => (story_trackers & @project.trackers.to_a).map(&:id) },
      :backlogs => { :sprints => sprints, :releases => releases, :product => product },
      :trackers => story_trackers.map { |t| { :id => t.id, :name => t.name } },
      :statuses => rb_statuses_json(story_trackers),
      :default_tracker_id => Backlogs.setting[:default_story_tracker].to_i,
      :story_points => rb_story_points_options,
      :can => {
        :create_stories => User.current.allowed_to?(:create_stories, @project),
        :update_stories => User.current.allowed_to?(:update_stories, @project),
        :create_sprints => User.current.allowed_to?(:create_sprints, @project),
        :update_sprints => User.current.allowed_to?(:update_sprints, @project),
        :close_completed => User.current.allowed_to?(:manage_versions, @project)
      },
      :settings => rb_view_settings,
      :new_story_position => Backlogs.setting[:new_story_position] == 'bottom' ? 'bottom' : 'top',
      :labels => rb_labels
    }
  end

  # 完了したスプリントは増え続けるので、新しいものから limit 件だけ返す
  def closed_sprints
    all = @project.closed_sprints.to_a
    limit = [params[:limit].to_i, CLOSED_SPRINTS].max
    newest = all.sort_by { |s| [s.effective_date || s.sprint_start_date || Date.new(0), s.id] }.last(limit).map(&:id).to_set
    # 並びは設定の順のまま
    backlogs = RbStory.backlogs_by_sprint(@project, all.select { |s| newest.include?(s.id) })
    render :json => { :sprints => backlogs.map { |b| sprint_backlog_json(b) }, :more => all.size > limit }
  end

  private

  CLOSED_SPRINTS = 10

  def rb_view_settings
    {
      :show_priority => !!Backlogs.setting[:show_priority],
      :autorefresh_wait => Backlogs.setting[:autorefresh_wait].to_i
    }
  end

  def sprint_backlog_json(backlog)
    sprint = backlog[:sprint]
    stories = rb_preload(backlog[:stories].to_a)
    open = sprint.status == 'open'
    {
      :kind => 'sprint', :id => sprint.id, :sprint => rb_sprint_json(sprint),
      :stories => stories.map { |s| rb_issue_json(s, :list => true) },
      :accepts_stories => sprint.status != 'closed',
      :can_add_story => open,
      :editable => sprint.status != 'closed' && User.current.allowed_to?(:update_sprints, sprint.project),
      :links => sprint_links(sprint, stories),
      :can_close => sprint.open? && stories.none? { |s| !s.closed? } && User.current.allowed_to?(:update_sprints, sprint.project),
      :can_reset => sprint.status != 'closed' && sprint.sprint_start_date.present? && User.current.allowed_to?(:reset_sprint, sprint.project)
    }
  end

  def link(label, url)
    { :label => l(label), :url => url }
  end

  def product_links
    links = [link(:label_stories, url_for(:controller => 'rb_queries', :action => 'show', :project_id => @project, :only_path => true))]
    links
  end

  def sprint_links(sprint, stories)
    links = []
    if User.current.allowed_to?(:view_taskboards, @project)
      # よく使うのでメニューに隠さず、見出しに出す
      links << link(:label_task_board, rbx_path('taskboards', sprint.id)).merge(:primary => true)
    end
    if stories.any?
      links << link(:label_stories_tasks, url_for(:controller => 'rb_queries', :action => 'show', :project_id => @project.id, :sprint_id => sprint, :only_path => true))
    end
    links << link(:label_version, version_path(sprint.id))
    links
  end
end
