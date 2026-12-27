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

    render :json => {
      :project => { :id => @project.id, :identifier => @project.identifier, :name => @project.name },
      :sprint => rb_sprint_json(@sprint),
      :statuses => rb_statuses_json([tracker]),
      :default_status_id => tracker.default_status_id,
      :warnings => tracker_warnings(tracker),
      :stories => stories.map { |story|
        rb_issue_json(story).merge(
          :tasks => story.children.visible.where(:tracker_id => tracker.id).order(:lft).map { |t| rb_issue_json(t) },
          :can_add_task => User.current.allowed_to?(:create_tasks, story.project)
        )
      },
      :user_id => User.current.id,
      :user_name => User.current.name,
      :users => rb_users_json(@project),
      :can => {
        :create_tasks => User.current.allowed_to?(:create_tasks, @project),
        :update_tasks => User.current.allowed_to?(:update_tasks, @project),
        :update_remaining_hours => User.current.allowed_to?(:update_remaining_hours, @project),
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

  # タスク用トラッカーの設定不足は、列が出ない・タスクを追加できない原因になるので画面で知らせる
  def tracker_warnings(tracker)
    warnings = []
    warnings << l(:error_rb_task_tracker_no_workflow, :tracker => tracker.name) if tracker.issue_statuses.empty?
    warnings << l(:error_rb_task_tracker_disabled, :tracker => tracker.name) unless @project.trackers.include?(tracker)
    warnings
  end

  def sprint_links
    links = [{ :label => l(:label_backlogs), :url => rbx_path('master_backlog', @project.identifier) }]
    links
  end
end
