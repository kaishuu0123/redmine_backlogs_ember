module BacklogsIssuePatch
  extend ActiveSupport::Concern

  included do
    belongs_to :release, :class_name => 'RbRelease', :foreign_key => 'release_id', :optional => true

    acts_as_list_with_gaps

    validates :release_relationship, :inclusion => { :in => RbStory::RELEASE_RELATIONSHIP }

    safe_attributes 'story_points', 'position', 'remaining_hours', 'release_id', 'release_relationship'

    before_save :backlogs_before_save
    after_save :backlogs_after_save

    include Backlogs::ActiveRecord::Attributes
  end

  def is_story?
    RbStory.trackers_include?(tracker_id)
  end

  def is_task?
    RbTask.tracker?(tracker_id)
  end

  def backlogs_issue_type
    return 'story' if is_story?

    is_task? ? 'task' : ''
  end

  # このチケットが属するストーリー (祖先のうちいちばん近いストーリー)
  def story
    @rb_story ||= new_record? ? story_of_new_issue : nearest_story_ancestor
  end

  def assignable_releases
    project.releases
  end

  def release_id=(rid)
    self.release = nil
    write_attribute(:release_id, rid)
  end

  private

  def story_of_new_issue
    parent = parent_id.present? ? Issue.find(parent_id) : nil
    return if parent.nil?

    parent.is_story? ? parent.becomes(RbStory) : parent.story
  end

  def nearest_story_ancestor
    Issue.where(:root_id => root_id, :tracker_id => RbStory.trackers).
      where('lft < ? and rgt > ?', lft, rgt).
      order(:lft => :desc).first&.becomes(RbStory)
  end

  def backlogs_before_save
    prepare_task_values if Backlogs.configured?(project) && (is_task? || story)
    self.remaining_hours = leaves.sum('COALESCE(remaining_hours, 0)').to_f unless leaves.empty?

    move_to_top if position.blank? || (@copied_from.present? && @copied_from.position == position)

    # scrub position from the journal by copying the new value to the old
    @attributes_before_change['position'] = position if @attributes_before_change
  end

  def prepare_task_values
    self.remaining_hours = estimated_hours if remaining_hours.blank?
    self.estimated_hours = remaining_hours if estimated_hours.blank?

    self.remaining_hours = 0 if status.backlog_is?(:success, tracker)

    self.fixed_version = story.fixed_version if story
    self.start_date = Date.today if start_date.blank? && status_id != tracker.default_status.id
  end

  def backlogs_after_save
    [parent_id, parent_id_was].compact.uniq.each { |pid| update_remaining_hours_of(Issue.find(pid)) }

    move_tasks_with_story if Backlogs.configured?(project) && is_story?
  end

  def update_remaining_hours_of(issue)
    hours = issue.leaves.sum('COALESCE(remaining_hours, 0)').to_f
    issue.update_attribute(:remaining_hours, hours) if hours != issue.remaining_hours
  end

  # ストーリーの下のタスクを、同じスプリントとタスク用トラッカーにそろえる
  def move_tasks_with_story
    # Issue の update_parent が呼ばれて繰り返さないように、コールバックを通さずに更新する。
    # PostgreSQL は "? is NULL" の型を推定できないため、条件は Ruby 側で組み立てる
    moved = if fixed_version_id.nil?
              ['fixed_version_id is not NULL or tracker_id <> ?', RbTask.tracker]
            else
              ['fixed_version_id is NULL or fixed_version_id <> ? or tracker_id <> ?', fixed_version_id, RbTask.tracker]
            end
    ids = RbTask.where(:root_id => root_id).where('lft > ? and rgt < ?', lft, rgt).where(moved).ids
    return if ids.empty?

    # ハッシュで渡すと lock_version が増えるので、SQL の形で渡す
    Issue.unscoped.where(:id => ids).update_all(
      ['updated_on = ?, fixed_version_id = ?, tracker_id = ?', updated_on, fixed_version_id, RbTask.tracker]
    )
  end
end

Issue.include(BacklogsIssuePatch)
