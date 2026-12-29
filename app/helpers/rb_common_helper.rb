module RbCommonHelper

  include CustomFieldsHelper

  def assignee_name_or_empty(story)
    story.blank? || story.assigned_to.blank? ? "" : "#{story.assigned_to.name}"
  end

  def story_points_or_empty(story)
    story.story_points.blank? ? "" : story.story_points
  end

  def status_label_or_default(story)
    #story.new_record? ? IssueStatus.default.name : story.status.name
    if story.new_record?
      story.default_status ? story.default_status.name : ""
    else
      story.status ? story.status.name : ""
    end
  end

  def project_name_or_empty(story)
    story.new_record? ? "" : story.project.name
  end

  def custom_fields_or_empty(story)
    return '' if story.new_record?
    res = ''
    story.custom_field_values.each{|value|
      res += "<p><b>#{h(value.custom_field.name)}</b>: #{simple_format_without_paragraph(h(show_value(value)))}</p>"
    }
    res.html_safe
  end

  def remaining_hours_or_empty(item)
    item.remaining_hours.blank? || item.remaining_hours==0 ? "" : item.remaining_hours
  end

end
