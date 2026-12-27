class RbImpedimentsController < RbApplicationController
  include RbCommonHelper

  def create
    attribs = params.to_unsafe_h.except('project_id', 'tracker_id', 'id', 'parent_issue_id')
    return unless blocked_issues_allowed?(attribs['blocks'], :create_impediments)

    begin
      impediment = nil
      RbTask.transaction do
        impediment = RbTask.create_with_relationships(attribs, User.current.id, @project.id, true)
      end
    rescue ActiveRecord::RecordInvalid => e
      return rb_validation_errors(e.record)
    end
    render_impediment(impediment)
  end

  def update
    impediment = RbTask.find(params[:id])
    return render_404 unless RbTask.tracker?(impediment.tracker_id)
    return unless authorize_issue_action(impediment, :update_impediments)

    attribs = params.to_unsafe_h.except('project_id', 'tracker_id', 'id', 'parent_issue_id')
    return unless status_change_allowed?(impediment, attribs['status_id'])
    return if attribs.key?('blocks') && !blocked_issues_allowed?(attribs['blocks'], :update_impediments)

    if impediment.update_with_relationships(attribs, true)
      render_impediment(impediment.reload)
    else
      rb_validation_errors(impediment)
    end
  end

  private

  def blocked_issues_allowed?(blocks, permission)
    ids = blocks.to_s.split(/\D+/).reject(&:blank?).map(&:to_i)
    issues = Issue.visible.where(:id => ids).to_a
    if ids.empty? || issues.size != ids.uniq.size
      rb_error(l(:error_rb_blocks_invalid))
      return false
    end
    issues.all? { |i| authorize_issue_action(i, permission) }
  end

  def render_impediment(impediment)
    render :json => {
      :item => rb_issue_json(impediment).merge(
        :blocks => impediment.relations_from.where(:relation_type => 'blocks').pluck(:issue_to_id).join(','))
    }
  end
end
