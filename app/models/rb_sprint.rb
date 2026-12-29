class RbSprint < Version
  validate :start_and_end_dates
  validate :duration_3months

  scope :closed, -> { where(:status => 'closed') }
  scope :open_or_locked, -> { where(:status => ['open', 'locked']) }
  scope :in_project, ->(project) { where(:project_id => project) }
  scope :by_date, -> { order(by_date_clause) }
  scope :open_sprints, ->(project) { open_or_locked.by_date.in_project(project) }
  scope :closed_sprints, ->(project) { closed.by_date.in_project(project) }

  # 開始日、終了日の順。日付のないものは最後 (降順の設定では最初)。
  # 日付が同じものは ID の順にして、DB によって並びが変わらないようにする
  def self.by_date_clause
    dir = Backlogs.setting[:sprint_sort_order] == 'desc' ? 'DESC' : 'ASC'
    Arel.sql(
      ['sprint_start_date', 'effective_date'].map { |column|
        "CASE WHEN #{table_name}.#{column} IS NULL THEN 1 ELSE 0 END #{dir}, #{table_name}.#{column} #{dir}"
      }.push("#{table_name}.id #{dir}").join(', ')
    )
  end

  def stories
    RbStory.sprint_backlog(self)
  end

  private

  def start_and_end_dates
    return unless effective_date && sprint_start_date && sprint_start_date >= effective_date

    errors.add(:base, I18n.t('error_sprint_end_before_start'))
  end

  def duration_3months
    return unless effective_date && sprint_start_date && effective_date > sprint_start_date + 3.months

    errors.add(:base, I18n.t('error_sprint_duration_maximum_three_months'))
  end
end
