# React 側の画面に渡す JSON を組み立てる。コントローラに include して使う。
module RbJsonHelper
  # 画面で使う文言。キーは JS 側のキー、値は翻訳キー。
  LABELS = {
    :product_backlog => :backlogs_product_backlog, :sprint => :label_rb_sprint,
    :phase_upcoming => :label_rb_phase_upcoming, :phase_current => :label_rb_phase_current,
    :phase_overdue => :label_rb_phase_overdue, :phase_closed => :label_rb_phase_closed,
    :new_story => :label_new_story, :new_sprint => :label_new_sprint, :new_task => :label_new_task,
    :close_completed => :label_close_completed_sprints, :confirm_close_completed => :label_rb_confirm_close_completed, :multiline => :label_rb_multiline,
    :autorefresh => :label_rb_autorefresh,
    :view_options => :label_view_options, :filter_tasks => :label_filter_tasks, :all_tasks => :label_all_tasks, :my_tasks => :label_my_tasks,
    :sprints => :label_rb_sprints_group, :backlogs => :label_backlogs, :users => :label_user_plural,
    :empty_stories => :label_rb_show_empty_stories, :closed_stories => :label_rb_show_closed_stories,
    :subject => :field_subject, :description => :field_description, :tracker => :field_tracker,
    :status => :field_status, :priority => :field_priority, :assignee => :field_assigned_to,
    :project => :field_project, :category => :field_category, :story_points => :field_story_points, :total_points => :label_total_points,
    :remaining_hours => :field_remaining_hours, :name => :field_name,
    :start_date => :field_start_date, :end_date => :field_effective_date,
    :time_entry_hours => :field_hours, :time_entry_comments => :field_comments,
    :time_entry_spent_on => :label_rb_work_date, :log_time => :button_log_time, :time_entry_user => :field_user,
    :save => :button_save, :cancel => :button_cancel, :create => :button_create,
    :edit => :button_edit, :open_issue => :label_rb_open_issue, :close => :button_close,
    :show_closed_sprints => :label_show_completed_sprints, :show_more_sprints => :label_rb_show_more_sprints, :refresh => :label_rb_refresh,
    :filter => :label_filter_plural, :my_items => :label_rb_my_items, :all => :label_all,
    :confirm_discard => :label_rb_confirm_discard, :loading => :label_loading,
    :none => :label_none, :task_board => :label_task_board, :menu => :label_rb_menu, :column_width => :label_column_width, :me => :label_me,
    :error => :label_rb_error, :no_data => :label_no_data
  }.freeze

  # 編集できる属性と、その文言 (LABELS のキー)
  RB_FIELD_LABELS = {
    'subject' => :subject, 'description' => :description, 'tracker_id' => :tracker, 'status_id' => :status,
    'story_points' => :story_points, 'assigned_to_id' => :assignee, 'remaining_hours' => :remaining_hours,
    'name' => :name, 'sprint_start_date' => :start_date, 'effective_date' => :end_date
  }.freeze

  def rb_labels
    LABELS.transform_values { |key| l(key) }
  end

  def rb_color(principal)
    return nil unless principal.is_a?(User)
    principal.backlogs_preference[:task_color]
  end

  # 一覧で 1 件ずつ読まないように、まとめて読み込む
  # :workflow => true は、ステータスの判定で参照するもの (作成者、ブロックしているチケット) も読む
  def rb_preload(issues, workflow: false)
    associations = [:tracker, :status, :priority, :project, :assigned_to, :category]
    associations += [{ :tracker => :default_status }, :author, { :relations_to => { :issue_from => :status } }] if workflow
    ActiveRecord::Associations::Preloader.new(:records => issues, :associations => associations).call
    issues
  end

  # :list => true はバックログの一覧用で、一覧で使わないものを省く。
  # 説明は件数が多いと大きく、変更できるステータスはチケットごとに問い合わせが走るので編集するときに取得する
  def rb_issue_json(issue, list: false)
    editable = issue.attributes_editable?(User.current)
    json = {
      :id => issue.id, :subject => issue.subject,
      :tracker_id => issue.tracker_id, :tracker => issue.tracker.name,
      :tracker_color => Backlogs.tracker_color(issue.tracker_id),
      :status_id => issue.status_id, :status => issue.status.name, :closed => issue.closed?,
      :story_points => issue.story_points,
      :priority_id => issue.priority_id, :priority => issue.priority&.name,
      :assigned_to_id => issue.assigned_to_id, :assignee => issue.assigned_to&.name,
      :color => rb_color(issue.assigned_to),
      :category => issue.category&.name,
      :project_id => issue.project_id, :project => issue.project.name,
      :fixed_version_id => issue.fixed_version_id,
      :parent_id => issue.parent_id, :remaining_hours => issue.remaining_hours,
      :estimated_hours => issue.estimated_hours, :position => issue.position,
      :editable => editable, :url => issue_path(issue)
    }
    unless list
      json[:description] = issue.description.to_s
      json[:allowed_status_ids] = rb_allowed_status_ids(issue)
    end
    json
  end

  # ワークフロー上、現在のユーザーが選べるステータス (現在値を含む)
  def rb_allowed_status_ids(issue)
    (issue.new_statuses_allowed_to(User.current).map(&:id) | [issue.status_id]).compact
  end

  def rb_sprint_json(sprint)
    {
      :id => sprint.id, :name => sprint.name, :description => sprint.description.to_s,
      :sprint_start_date => sprint.sprint_start_date, :effective_date => sprint.effective_date,
      :status => sprint.status, :project_id => sprint.project_id
    }
  end

  def rbx_path(*parts)
    [Redmine::Utils.relative_url_root.to_s, 'rb', *parts].join('/')
  end

  def rb_users_json(project)
    project.assignable_users.sort.map { |u|
      { :id => u.id, :name => u.name, :color => rb_color(u), :me => u.id == User.current.id }
    }
  end

  def rb_statuses_json(trackers)
    trackers.flat_map { |t| t.issue_statuses.to_a }.uniq.sort_by(&:position).map { |s|
      { :id => s.id, :name => s.name, :closed => s.is_closed? }
    }
  end

  def rb_story_points_options
    Backlogs.setting[:story_points].to_s.split(',').map(&:strip).reject(&:blank?).map(&:to_f)
  end

  # 画面が編集を始めた時点の値 (original) と、いまの値が違う項目があれば 409 を返す。
  # 他の人の変更を、気づかずに上書きしないようにする。original を送らない操作 (並べ替えなど) は確認しない
  def unchanged_since_opened?(record)
    original = params.to_unsafe_h['original']
    return true unless original.is_a?(Hash)

    changed = original.reject { |name, value| rb_same_value?(record, name, value) }.keys
    return true if changed.empty?

    fields = changed.map { |name| l(LABELS.fetch(RB_FIELD_LABELS.fetch(name))) }.join(', ')
    rb_error(l(:error_rb_conflict, :fields => fields), :conflict)
    false
  end

  # 画面の入力欄の値と比べられる形にそろえる
  def rb_same_value?(record, name, value)
    return true unless RB_FIELD_LABELS.key?(name) && record.has_attribute?(name)

    current = record[name]
    case current
    when Numeric then Float(value.to_s, :exception => false) == current.to_f
    when Date then current.iso8601 == value
    else current.to_s.gsub("\r\n", "\n") == value.to_s.gsub("\r\n", "\n")
    end
  end

  def rb_validation_errors(record)
    render :json => { :errors => record.errors.full_messages }, :status => :unprocessable_content
  end

  def rb_error(message, status = :unprocessable_content)
    render :json => { :errors => [message] }, :status => status
  end
end
