require 'date'

class RbSprint < Version

  validate :start_and_end_dates
  validate :duration_3months

  def start_and_end_dates
    errors.add(:base, I18n.t("error_sprint_end_before_start")) if self.effective_date && self.sprint_start_date && self.sprint_start_date >= self.effective_date
  end

  def duration_3months
    errors.add(:base, I18n.t('error_sprint_duration_maximum_three_months')) if self.effective_date && self.sprint_start_date && self.effective_date > self.sprint_start_date + 3.months
  end

  scope :open_sprints, lambda { |project| open_or_locked.by_date.in_project(project) }
  scope :closed_sprints, lambda { |project| closed.by_date.in_project(project) }

  scope :closed, -> { where(:status => 'closed') }
  scope :open_or_locked, -> { where(:status => ['open', 'locked']) }

  def self.by_date_clause
    dir = Backlogs.setting[:sprint_sort_order] == 'desc' ? 'DESC' : 'ASC'
    Arel.sql(
    "CASE WHEN #{table_name}.sprint_start_date IS NULL THEN 1 ELSE 0 END #{dir},
     #{table_name}.sprint_start_date #{dir},
     CASE WHEN #{table_name}.effective_date IS NULL THEN 1 ELSE 0 END #{dir},
     #{table_name}.effective_date #{dir}"
    )
  end
  scope :by_date, -> { order(by_date_clause) }
  scope :in_project, lambda {|project| where(:project_id => project) }

  #depending on sharing mode
  #return array of projects where this sprint is visible
  def shared_to_projects(scope_project)
    @shared_projects ||=
      begin
        # Project used when fetching tree sharing
        r = self.project.root? ? self.project : self.project.root
        # Project used for other sharings
        p = self.project
        Project.visible.joins('LEFT OUTER JOIN versions ON versions.project_id = projects.id').
          includes(:versions).
          where(["#{Version.table_name}.id = #{id}" +
          " OR (#{Project.table_name}.status <> #{Project::STATUS_ARCHIVED} AND (" +
          " 'system' = ? " +
          " OR (#{Project.table_name}.lft >= #{r.lft} AND #{Project.table_name}.rgt <= #{r.rgt} AND ? = 'tree')" +
          " OR (#{Project.table_name}.lft > #{p.lft} AND #{Project.table_name}.rgt < #{p.rgt} AND ? IN ('hierarchy', 'descendants'))" +
          " OR (#{Project.table_name}.lft < #{p.lft} AND #{Project.table_name}.rgt > #{p.rgt} AND ? = 'hierarchy')" +
          "))",sharing,sharing,sharing,sharing]).order('lft').distinct
      end
    @shared_projects
  end

  def stories
    return RbStory.sprint_backlog(self)
  end

  def points
    return stories.inject(0){|sum, story| sum + story.story_points.to_i}
  end


end
