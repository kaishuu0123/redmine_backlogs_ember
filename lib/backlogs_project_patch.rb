module BacklogsProjectPatch
  extend ActiveSupport::Concern

  included do
    include Backlogs::ActiveRecord::Attributes
  end

  def scrum_statistics
    # 計算が重いので、結果を使い回す
    @scrum_statistics ||= Backlogs::Statistics.new(self)
  end

  def open_sprints
    RbSprint.open_sprints(self)
  end

  def closed_sprints
    RbSprint.closed_sprints(self)
  end

  # 今日が期間内で、このプロジェクトのストーリーがあるスプリント
  def active_sprint
    @active_sprint ||= begin
      now = (Time.zone || Time).now
      open_sprints.
        where("#{RbSprint.table_name}.status = 'open' and sprint_start_date <= ? and effective_date >= ?", now.end_of_day, now.beginning_of_day).
        map { |v| v.becomes(RbSprint) }.
        find { |sprint| sprint.stories.any? { |story| story.project_id == id } }
    end
  end

  # かんばんのメニューで開くスプリント。期間中のものがなければ、
  # 次に始まるもの、それもなければ終了日がいちばん新しいものを選ぶ
  def board_sprint
    return active_sprint if active_sprint

    sprints = board_sprints
    upcoming = sprints.select { |s| s.sprint_start_date && s.sprint_start_date > User.current.today }
    upcoming.min_by(&:sprint_start_date) || sprints.max_by { |s| s.effective_date || Date.new(0) }
  end

  # かんばんのメニューに並べるスプリント。開始日の順
  def board_sprints
    open_sprints.to_a.select { |s| s.status == 'open' }.
      sort_by { |s| [s.sprint_start_date || Date.new(9999), s.id] }
  end

end

Project.include(BacklogsProjectPatch)
