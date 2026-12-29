module BacklogsIssueStatusPatch
  STATES = [:success, :failure, :new, :in_progress].freeze

  # ステータスを 4 つの状態に分ける
  def backlog(tracker)
    return default_done_ratio.nil? || default_done_ratio == 100 ? :success : :failure if is_closed?

    tracker.default_status_id == id || default_done_ratio == 0 ? :new : :in_progress
  end

  def backlog_is?(states, tracker)
    states = Array(states)
    raise ArgumentError, "Not a valid state set #{states.inspect}" unless (states - STATES).empty?

    states.include?(backlog(tracker))
  end
end

IssueStatus.include(BacklogsIssueStatusPatch)
