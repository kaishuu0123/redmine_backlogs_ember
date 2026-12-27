class RbTaskboardsController < RbApplicationController
  include RbCommonHelper

  def show
  end

  def data
    tracker = Tracker.find(RbTask.tracker)
    stories = @sprint.stories.to_a
    if Backlogs.setting[:taskboard_view_story_order] == 'alpha'
      stories = stories.sort_by { |s| s.subject.to_s.downcase }
    end
    impediments = @sprint.impediments.visible.order(:position).map { |i| i.becomes(RbTask) }

    render :json => {
      :project => { :id => @project.id, :identifier => @project.identifier, :name => @project.name },
      :sprint => rb_sprint_json(@sprint),
      :statuses => rb_statuses_json([tracker]),
      :default_status_id => tracker.default_status_id,
      :stories => stories.map { |story|
        rb_issue_json(story).merge(
          :tasks => story.children.visible.where(:tracker_id => tracker.id).order(:lft).map { |t| rb_issue_json(t) },
          :can_add_task => User.current.allowed_to?(:create_tasks, story.project)
        )
      },
      :impediments => impediments.map { |i|
        rb_issue_json(i).merge(:blocks => i.relations_from.where(:relation_type => 'blocks').pluck(:issue_to_id).join(','))
      },
      :users => rb_users_json(@project),
      :can => {
        :create_tasks => User.current.allowed_to?(:create_tasks, @project),
        :update_tasks => User.current.allowed_to?(:update_tasks, @project),
        :update_remaining_hours => User.current.allowed_to?(:update_remaining_hours, @project),
        :create_impediments => User.current.allowed_to?(:create_impediments, @project),
        :update_impediments => User.current.allowed_to?(:update_impediments, @project),
        :log_time => Backlogs.setting[:timelog_from_taskboard] == 'enabled' && User.current.allowed_to?(:log_time, @project),
        :log_time_for_others => User.current.allowed_to?(:edit_time_entries, @project)
      },
      :settings => {
        :show_priority => !!Backlogs.setting[:show_priority],
        :autorefresh_wait => Backlogs.setting[:autorefresh_wait].to_i
      },
      :links => sprint_links,
      :labels => rb_labels
    }
  end

  def current
    sprint = @project.active_sprint
    if sprint
      redirect_to controller: 'rb_taskboards', action: 'show', sprint_id: sprint
    else
      redirect_back_or_default(project_url(@project))
    end
  end

  private

  def sprint_links
    links = [{ :label => l(:label_backlogs), :url => rbx_path('master_backlog', @project.identifier) }]
    links << { :label => l(:label_wiki), :url => rbx_path('wikis', @sprint.id) } if @project.module_enabled?('wiki')
    links << { :label => l(:label_impediments), :url => rbx_path('issues', 'impediments', 'sprint', @sprint.id) }
    links
  end
end
