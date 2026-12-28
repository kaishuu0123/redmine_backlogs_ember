# frozen_string_literal: true

# プロジェクトメニューの「かんばん」にぶら下げるスプリントの一覧
module BacklogsBoardMenu
  # 選べるスプリントがあるときは、下に開くことが分かるように印を付ける
  def self.caption(project)
    label = I18n.t(:label_task_board)
    project && project.board_sprints.size > 1 ? "#{label} ▾" : label
  end

  def self.items(project)
    sprints = project.board_sprints
    return [] if sprints.size < 2

    sprints.map do |sprint|
      phase = phase_of(sprint, User.current.today)
      caption = phase ? "#{sprint.name}（#{I18n.t("label_rb_phase_#{phase}")}）" : sprint.name
      Redmine::MenuManager::MenuItem.new(
        :"rb_taskboard_#{sprint.id}",
        { controller: 'rb_taskboards', action: 'show', sprint_id: sprint.id },
        caption: caption
      )
    end
  end

  # frontend/src/logic.ts の sprintPhase と同じ分け方 (ここに並ぶのは開いているものだけ)
  def self.phase_of(sprint, today)
    return 'upcoming' if sprint.sprint_start_date && sprint.sprint_start_date > today
    return 'overdue' if sprint.effective_date && sprint.effective_date < today
    'current' if sprint.sprint_start_date && sprint.effective_date
  end
end
