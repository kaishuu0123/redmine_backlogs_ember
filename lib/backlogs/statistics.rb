module Backlogs
  # 終了したスプリントから求めるベロシティ
  class Statistics
    # ベロシティの平均に使うスプリントの数
    VELOCITY_SPRINTS = 5

    def initialize(project)
      @project = project
    end

    # 終了日を過ぎた直近のスプリント (新しい順)
    def past_sprints
      @past_sprints ||= RbSprint.where(:project_id => @project.id).
        where.not(:sprint_start_date => nil).
        where(:effective_date => ...Date.today).
        order(:effective_date => :desc, :id => :desc).
        limit(VELOCITY_SPRINTS).to_a
    end

    # そのスプリントのストーリーのうち、完了したもののポイント。
    # 終了日より後に完了しても、スプリントに残っていれば数える。
    def accepted_points(sprint)
      done = IssueStatus.where(:is_closed => true, :default_done_ratio => [nil, 100])
      RbStory.where(:fixed_version_id => sprint.id, :tracker_id => RbStory.trackers, :status_id => done).sum(:story_points).to_f
    end

    def velocity
      return nil if past_sprints.empty?

      past_sprints.sum { |sprint| accepted_points(sprint) } / past_sprints.size
    end
  end
end
