class RbMasterBacklogsController < RbApplicationController
  include RbCommonHelper

  def show
  end

  def data
    sharing = !!Backlogs.setting[:sharing_enabled]
    droppable_sprints = droppable_map(@project.droppable_sprints)
    droppable_releases = droppable_map(@project.droppable_releases)
    pbl_project_ids = @project.projects_in_shared_product_backlog.map(&:id)

    sprints = RbStory.backlogs_by_sprint(@project, @project.open_shared_sprints).map { |b|
      sprint_backlog_json(b, droppable_sprints, sharing)
    }
    releases = RbStory.backlogs_by_release(@project, @project.open_releases_by_date).map { |b|
      release = b[:release]
      stories = b[:stories].to_a
      {
        :kind => 'release', :id => release.id, :release => rb_release_json(release),
        :stories => stories.map { |s| rb_issue_json(s) },
        :accepts_project_ids => sharing ? droppable_releases.fetch(release.id, []) : [release.project_id],
        :create_project_ids => create_project_ids(release.shared_to_projects(@project), sharing),
        :editable => User.current.allowed_to?(:modify_releases, release.project),
        :links => [link(:label_release, rbx_path('release', release.id))]
      }
    }
    product = {
      :kind => 'product', :id => nil,
      :stories => RbStory.product_backlog(@project).to_a.map { |s| rb_issue_json(s) },
      :accepts_project_ids => pbl_project_ids,
      :create_project_ids => create_project_ids(@project.projects_in_shared_product_backlog, sharing),
      :links => product_links
    }

    story_trackers = RbStory.trackers(:type => :trackers)
    projects = Project.where(:id => [@project.id] | sprints.flat_map { |b| b[:create_project_ids] } |
                                    releases.flat_map { |b| b[:create_project_ids] } | product[:create_project_ids]).to_a

    render :json => {
      :project => { :id => @project.id, :identifier => @project.identifier, :name => @project.name },
      :backlogs => { :sprints => sprints, :releases => releases, :product => product },
      :projects => projects.map { |p|
        { :id => p.id, :name => p.name, :tracker_ids => (story_trackers & p.trackers.to_a).map(&:id) }
      },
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

  def closed_sprints
    droppable = droppable_map(@project.droppable_sprints)
    sharing = !!Backlogs.setting[:sharing_enabled]
    backlogs = RbStory.backlogs_by_sprint(@project, @project.closed_shared_sprints)
    render :json => backlogs.map { |b| sprint_backlog_json(b, droppable, sharing) }
  end

  private

  def rb_view_settings
    {
      :show_priority => !!Backlogs.setting[:show_priority],
      :show_project_name => !!Backlogs.setting[:show_project_name] || !!Backlogs.setting[:sharing_enabled],
      :autorefresh_wait => Backlogs.setting[:autorefresh_wait].to_i
    }
  end

  def droppable_map(rows)
    rows.to_a.each_with_object(Hash.new { |h, k| h[k] = [] }) { |row, map|
      row['list'].to_s.split(',').each { |id| map[id.to_i] << row['project'].to_i }
    }
  end

  def create_project_ids(projects, sharing)
    list = sharing ? projects.to_a : [@project]
    list.select { |p| User.current.allowed_to?(:create_stories, p) }.map(&:id)
  end

  def sprint_backlog_json(backlog, droppable, sharing)
    sprint = backlog[:sprint]
    stories = backlog[:stories].to_a
    open = sprint.status == 'open'
    {
      :kind => 'sprint', :id => sprint.id, :sprint => rb_sprint_json(sprint),
      :stories => stories.map { |s| rb_issue_json(s) },
      :accepts_project_ids => sprint.status == 'closed' ? [] : (sharing ? droppable.fetch(sprint.id, []) : [sprint.project_id]),
      :create_project_ids => open ? create_project_ids(sprint.shared_to_projects(@project), sharing) : [],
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
    if BacklogsPrintableCards::CardPageLayout.selected
      links << link(:label_product_cards, url_for(:controller => 'rb_stories', :action => 'index', :project_id => @project.identifier, :format => 'pdf', :only_path => true))
    end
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
      if BacklogsPrintableCards::CardPageLayout.selected
        links << link(:label_sprint_cards, url_for(:controller => 'rb_stories', :action => 'index', :project_id => @project.identifier, :sprint_id => sprint, :format => 'pdf', :only_path => true))
      end
    end
    links << link(:label_version, version_path(sprint.id))
    links
  end
end
