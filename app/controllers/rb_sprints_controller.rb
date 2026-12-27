# Responsible for exposing sprint CRUD. It SHOULD NOT be used
# for displaying the taskboard since the taskboard is a management
# interface used for managing objects within a sprint. For
# info about the taskboard, see RbTaskboardsController
class RbSprintsController < RbApplicationController
  include RbCommonHelper

  def create
    sprint = RbSprint.new(rb_sprint_params)

    #share the sprint according to the global setting
    default_sharing = Backlogs.setting[:sharing_new_sprint_sharingmode]
    if default_sharing && sprint.allowed_sharings.include?(default_sharing)
      sprint.sharing = default_sharing
    end

    save_and_render(sprint)
  end

  def update
    @sprint.assign_attributes(rb_sprint_params)
    save_and_render(@sprint)
  end

  def reset
    unless @sprint.sprint_start_date
      return rb_error(l(:error_rb_sprint_without_start_date))
    end

    ids = []
    default_status_id = Tracker.find(Backlogs.setting[:task_tracker]).default_status_id
    Issue.transaction do
      Issue.where(fixed_version_id: @sprint.id).find_each {|issue|
        ids << issue.id
        issue.update!(:created_on => @sprint.sprint_start_date.to_time, :status_id => default_status_id)
      }
      if ids.size != 0
        ids = ids.map { |id| Integer(id) }.join(',')
        Issue.connection.execute("update issues set updated_on = created_on where id in (#{ids})")

        Journal.connection.execute("delete from journal_details where journal_id in (select id from journals where journalized_type = 'Issue' and journalized_id in (#{ids}))")
        Journal.connection.execute("delete from journals where (notes is null or notes = '') and journalized_type = 'Issue' and journalized_id in (#{ids})")
        Journal.connection.execute("update journals
                                     set created_on = (select created_on
                                                       from issues
                                                       where journals.journalized_id = issues.id)
                                     where journalized_type = 'Issue' and journalized_id in (#{ids})")
      end
    end

    render :json => { :ok => true }
  end

  def close_completed
    @project.close_completed_versions

    redirect_to :controller => 'rb_master_backlogs', :action => 'show', :project_id => @project
  end

  def close
    if @sprint.stories.open.any?
      rb_error(l(:error_cannot_close_sprint_with_open_stories))
    elsif @sprint.update(:status => 'closed')
      render :json => { :ok => true }
    else
      rb_validation_errors(@sprint)
    end
  end

  private

  def save_and_render(sprint)
    if sprint.save
      render :json => { :sprint => rb_sprint_json(sprint) }
    else
      rb_validation_errors(sprint)
    end
  end

  def rb_sprint_params
    permitted = [:name, :sprint_start_date, :effective_date, :description]

    case action_name
    when 'create'
      params.permit(*permitted).merge(project_id: @project.id)
    else
      params.permit(*permitted)
    end
  end
end
