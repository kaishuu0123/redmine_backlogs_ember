class RbStoriesController < RbApplicationController
  include RbCommonHelper

  # 画面から変更を受け付ける属性
  ATTRIBUTES = %w(subject description tracker_id status_id priority_id assigned_to_id
                  story_points fixed_version_id release_id).freeze

  # チケット番号にマウスを乗せたときの詳細
  def tooltip
    issue = Issue.visible.find_by(:id => params[:id])
    return render_404 unless issue

    item = issue.becomes(RbStory.trackers_include?(issue.tracker_id) ? RbStory : RbTask)
    render :partial => 'tooltip', :object => item
  end

  # 編集中のストーリーで選べるステータス (一覧には含めない)
  def statuses
    story = RbStory.find(params[:id])
    return render_404 unless story.is_story?
    return unless authorize_issue_action(story, :update_stories)

    render :json => { :allowed_status_ids => rb_allowed_status_ids(story) }
  end

  def create
    attribs = story_attributes
    story = RbStory.new
    story.project = @project
    return unless authorize_issue_action(story, :create_stories)

    story.author = User.current
    story.tracker_id = attribs.delete('tracker_id')
    return rb_error(l(:error_rb_invalid_tracker)) unless story_tracker?(story, story.tracker_id)

    story.status = story.tracker.default_status
    attribs.delete('status_id')
    story.attributes = attribs
    return unless release_allowed?(story)

    if RbStory.save_and_position(story, position_params)
      render :json => { :item => rb_issue_json(story) }
    else
      rb_validation_errors(story)
    end
  end

  def update
    story = RbStory.find(params[:id])
    return render_404 unless story.is_story?
    return unless authorize_issue_action(story, :update_stories)
    return unless story.attributes_editable?(User.current) || deny

    attribs = story_attributes
    return unless status_change_allowed?(story, attribs['status_id'])
    if attribs.key?('tracker_id') && !story_tracker?(story, attribs['tracker_id'])
      return rb_error(l(:error_rb_invalid_tracker))
    end
    return unless release_allowed?(story, attribs['release_id'])

    if story.update_and_position(attribs.merge(position_params))
      render :json => { :item => rb_issue_json(story.reload) }
    else
      rb_validation_errors(story)
    end
  end

  private

  def deny
    render_403
    false
  end

  def story_attributes
    params.to_unsafe_h.slice(*ATTRIBUTES).to_h
  end

  def position_params
    params.to_unsafe_h.slice('prev_id', 'next_id').to_h
  end

  def story_tracker?(story, tracker_id)
    RbStory.trackers_include?(tracker_id) && story.project.trackers.map(&:id).include?(tracker_id.to_i)
  end

  def release_allowed?(story, release_id = story.release_id)
    return true if release_id.blank? || release_id.to_i == story.release_id_was.to_i && !story.new_record?
    return true if story.project.releases.any? { |r| r.id == release_id.to_i }

    rb_error(l(:error_rb_invalid_release))
    false
  end
end
