class RbTasksController < RbApplicationController
  include RbCommonHelper

  around_action :serialize_writes

  def create
    attribs = params.to_unsafe_h.except('project_id', 'tracker_id', 'id')
    parent = Issue.visible.find_by(:id => attribs['parent_issue_id'])
    return rb_error(l(:error_rb_parent_required)) unless parent
    return unless authorize_issue_action(parent, :create_tasks)
    return render_403 unless User.current.allowed_to?(:manage_subtasks, parent.project)

    begin
      task = RbTask.create_with_relationships(attribs, User.current.id, parent.project_id)
    rescue ActiveRecord::RecordInvalid => e
      return rb_validation_errors(e.record)
    end

    parent.becomes(RbStory).story_follow_task_state if parent.is_story?
    render :json => { :item => rb_issue_json(task.reload) }
  end

  def update
    task = RbTask.find_by(:id => params[:id])
    return rb_error(l(:error_task_not_exist), :not_found) unless task && task.visible? && RbTask.tracker?(task.tracker_id)

    attribs = params.to_unsafe_h.except('project_id', 'tracker_id', 'id')
    unless User.current.allowed_to?(:update_tasks, task.project)
      return render_403 unless User.current.allowed_to?(:update_remaining_hours, task.project)

      # 残り時間の更新権限だけを持つユーザーは、他の項目を変更できない
      attribs = attribs.slice('remaining_hours')
    end
    return unless status_change_allowed?(task, attribs['status_id'])
    parent_id = attribs['parent_issue_id'].presence
    if parent_id && parent_id.to_i != task.parent_id
      return rb_error(l(:error_rb_parent_required)) unless Issue.visible.exists?(:id => parent_id)
      return render_403 unless User.current.allowed_to?(:manage_subtasks, task.project)
    end

    return unless unchanged_since_opened?(task)

    if task.update_with_relationships(attribs)
      story = task.reload.story
      story.story_follow_task_state if story
      render :json => { :item => rb_issue_json(task.reload) }
    else
      rb_validation_errors(task)
    end
  end
end
