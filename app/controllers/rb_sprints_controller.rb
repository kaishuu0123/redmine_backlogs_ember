# Responsible for exposing sprint CRUD. It SHOULD NOT be used
# for displaying the taskboard since the taskboard is a management
# interface used for managing objects within a sprint. For
# info about the taskboard, see RbTaskboardsController
class RbSprintsController < RbApplicationController
  include RbCommonHelper

  around_action :serialize_writes, :only => :update

  def show
    render :json => { :sprint => rb_sprint_json(@sprint) }
  end

  def create
    sprint = RbSprint.new(rb_sprint_params)
    save_and_render(sprint)
  end

  def update
    return unless unchanged_since_opened?(@sprint)

    @sprint.assign_attributes(rb_sprint_params)
    save_and_render(@sprint)
  end

  def close_completed
    @project.close_completed_versions

    render :json => { :ok => true }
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
