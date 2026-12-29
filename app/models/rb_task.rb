class RbTask < Issue
  def self.tracker
    Backlogs.setting[:task_tracker].presence&.to_i
  end

  def self.tracker?(tracker_id)
    tracker == tracker_id.to_i
  end

  # params のうち、現在のユーザーが設定できる属性だけを返す
  def self.rb_safe_attributes(params, project_id = params[:project_id])
    # どの属性が設定できるかは、プロジェクトによって変わる
    names = Issue.new(:project_id => project_id).safe_attribute_names
    # lft と rgt は acts_as_nested_set が扱う
    params.select { |key, _value| names.include?(key) && key != 'lft' && key != 'rgt' }.to_h
  end

  def self.create_with_relationships(params, user_id, project_id)
    attribs = rb_safe_attributes(params, project_id).to_h.merge(
      'author_id' => user_id, 'tracker_id' => tracker, 'project_id' => project_id
    )

    task = new(attribs)
    task.start_date = Issue.find(params['parent_issue_id']).start_date if params['parent_issue_id']
    task.save!

    task.move_before(params['next'])
    task.time_entry_add(params)
    task
  end

  def update_with_relationships(params)
    time_entry_add(params)

    result = journalized_update_attributes(RbTask.rb_safe_attributes(params, project_id))
    return false unless result

    move_before(params[:next]) if params.has_key?(:next)
    update_remaining_hours(params[:remaining_hours]) if params.has_key?(:remaining_hours)
    result
  end

  # 同じストーリーの中で、id のタスクの前に移す。id が空なら末尾に置く
  def move_before(id)
    if id.blank?
      last = siblings.to_a.last
      move_to_right_of(last) if last
    else
      move_to_left_of(Issue.find(id))
    end
  end

  # コメントだけが入力された場合も、書いた内容を失わないように 0 時間で記録する
  def time_entry_add(params)
    return if params[:time_entry_hours].blank? && params[:time_entry_comments].blank?
    return unless User.current.allowed_to?(:log_time, project)

    # 他のユーザーの分は、作業時間を編集できる場合だけ記録できる
    other = params[:time_entry_user_id].to_i
    user_id = User.current.allowed_to?(:edit_time_entries, project) && other != 0 ? other : User.current.id

    entry = TimeEntry.new(:issue => self, :project => project)
    entry.user_id = user_id
    entry.author = User.current
    entry.spent_on = params[:time_entry_spent_on].presence || Date.today
    entry.hours = params[:time_entry_hours].to_s.tr(',', '.').to_f
    entry.activity = TimeEntryActivity.default || TimeEntryActivity.first
    entry.comments = params[:time_entry_comments]
    time_entries << entry
  end

  private

  def update_remaining_hours(value)
    hours = Float(value.to_s.tr(',', '.'), :exception => false)
    if hours
      self.remaining_hours = hours
    else
      Rails.logger.warn("#{value} is wrong format for remaining hours.")
    end

    # ストーリーがバックログにある場合は、スプリントがない
    sprint_start = story.fixed_version&.becomes(RbSprint)&.sprint_start_date if story
    # スプリントが始まる前は、見積りも合わせて変える
    self.estimated_hours = remaining_hours if sprint_start.nil? || Date.today < sprint_start
    save
  end
end
