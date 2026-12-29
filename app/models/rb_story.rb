class RbStory < Issue
  acts_as_list_with_gaps
  RELEASE_RELATIONSHIP = %w(auto initial continued added).freeze

  # プロジェクトのバックログ 1 つ分のストーリー。
  # sprint を指定するとそのスプリント、release を指定するとそのリリース (スプリント未定のもの)、
  # どちらもなければプロダクトバックログ (未完了のもの)
  scope :backlog_scope, lambda { |options|
    stories = where(:project_id => options[:project], :tracker_id => trackers)

    if options[:sprint]
      stories.where(:fixed_version_id => options[:sprint]).includes(:project, :fixed_version)
    elsif options[:release]
      stories.where(:fixed_version_id => nil, :release_id => options[:release]).includes(:project, :release)
    else
      stories.where(:fixed_version_id => nil, :release_id => nil,
                    :status_id => IssueStatus.where(:is_closed => false)).includes(:project, :status)
    end
  }

  def self.backlog(project_id, sprint_id, release_id)
    visible.order("#{table_name}.position").
      backlog_scope(:project => project_id, :sprint => sprint_id, :release => release_id)
  end

  def self.product_backlog(project)
    backlog(project.id, nil, nil)
  end

  def self.sprint_backlog(sprint)
    backlog(sprint.project.id, sprint.id, nil)
  end

  def self.release_backlog(release)
    backlog(release.project.id, nil, release.id)
  end

  # 前後のストーリーを正しく扱うため、スプリントやリリースごとに問い合わせる
  def self.backlogs_by_sprint(project, sprints)
    sprints.map { |sprint| { :sprint => sprint, :stories => backlog(project.id, sprint.id, nil) } }
  end

  def self.backlogs_by_release(project, releases)
    releases.map { |release| { :release => release, :stories => backlog(project.id, nil, release.id) } }
  end

  def self.save_and_position(story, params)
    params['prev'] = params.delete('prev_id') if params.include?('prev_id')
    params['next'] = params.delete('next_id') if params.include?('next_id')
    params['prev'] = nil if (['next', 'prev'] - params.keys).size == 2

    result = story.save
    story.position!(params)
    result
  end

  # :type => :trackers ならトラッカー、:string ならカンマ区切りの ID、指定なしなら ID の配列
  def self.trackers(options = {})
    options = { :type => options } if options.is_a?(Symbol)

    trackers = Tracker.where(:id => Backlogs.setting[:story_trackers].presence || []).to_a
    trackers &= options[:project].trackers if options[:project]
    trackers = trackers.sort_by(&:position)

    case options[:type]
    when :trackers then trackers
    when :array, nil then trackers.map(&:id)
    when :string then trackers.map(&:id).join(',')
    else raise ArgumentError, "Unexpected return type #{options[:type].inspect}"
    end
  end

  def self.trackers_include?(tracker_id)
    Array(Backlogs.setting[:story_trackers]).map(&:to_i).include?(tracker_id.to_i)
  end

  def list_with_gaps_options
    { :project => project_id, :sprint => fixed_version_id, :release => release_id }
  end

  def tasks
    children
  end

  def points_display(notsized = '-')
    return notsized if story_points.blank?

    story_points == 0 ? 'S' : story_points.to_s
  end

  def update_and_position(params)
    params['prev'] = params.delete('prev_id') if params.include?('prev_id')
    params['next'] = params.delete('next_id') if params.include?('next_id')
    position!(params)

    # lft と rgt は acts_as_nested_set が扱う
    attribs = params.select { |k, _v| !['prev', 'id', 'project_id', 'lft', 'rgt'].include?(k) && RbStory.column_names.include?(k) }

    journalized_update_attributes(attribs.to_enum.to_h)
  end

  def position!(params)
    if params.include?('prev')
      # prev の後ろに置く。prev がなければ先頭
      params['prev'].blank? ? move_to_top : move_after(RbStory.find(params['prev']))
    elsif params.include?('next')
      params['next'].blank? ? move_to_bottom : move_before(RbStory.find(params['next']))
    end
  end

  # タスクがすべて完了したら、ストーリーを指定のステータスにする。
  # 以前の「ゆるく反映」(loose) の設定が残っている環境も、この動きにする
  def story_follow_task_state
    return unless %w(close loose).include?(Backlogs.setting[:story_follow_task_status])
    return if status.is_closed?

    status_id = Backlogs.setting[:story_close_status_id].to_i
    return if status_id == 0

    reload # we might be stale at this point
    return unless tasks.all?(&:closed?)

    journalized_update_attributes(:status_id => status_id) # no need to position
  end

  # 子のタスクには、自分をストーリーとして覚えさせる。戻り値は relation のまま返す
  def descendants(*args)
    relation = super
    relation.each do |issue|
      issue.instance_variable_set(:@rb_story, self) if issue.is_task? && id == (issue.parent_id || issue.parent_issue_id)
    end
    relation
  end
end
