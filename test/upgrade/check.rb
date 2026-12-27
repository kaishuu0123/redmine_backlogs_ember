def check(label, actual, expected)
  abort "NG #{label}: expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
  puts "ok #{label}"
end

Setting.clear_cache
project = Project.find(1)
User.current = User.find_by!(:admin => true)

check 'migrated', Backlogs.migrated?, true
check 'configured', Backlogs.configured?(project), true
check 'issue count', Issue.count, 4
check 'story points', Issue.where(:id => [1, 2, 3]).order(:id).pluck(:story_points), [5.0, 3.0, 2.0]
check 'positions kept', Issue.order(:id).pluck(:position), [200, 300, 100, 400]
check 'product backlog order', RbStory.product_backlog(project).map(&:id), [3, 2]
check 'sprint backlog', RbSprint.find(1).stories.map(&:id), [1]
check 'release', Issue.find(1).release.name, 'Release 2014'
check 'multiview', RbReleaseMultiview.first.releases.map(&:id), [1]
history = RbIssueHistory.find_by!(:issue_id => 1).history
# 読み込み時に当日分の行が補われるため、旧データの2行が残っていることを確認する
check 'history', [history.first(2).map { |h| h[:date] }, history[1][:story_points], history[1][:tracker]], [[Date.new(2014, 2, 23), Date.new(2014, 3, 1)], 5.0, :story]
check 'sprint burndown data', RbSprintBurndown.first.stories, [1]
check 'user preference', User.current.backlogs_preference[:task_color], '#AABBCC'
check 'project settings', project.rb_project_settings.show_in_scrum_stats, true

# 過去スプリントのベロシティが計算でき、書き込みもできる
RbStory.find(1).journalized_update_attributes!(:status_id => IssueStatus.where(:is_closed => true).first.id)
check 'velocity', project.scrum_statistics.statistics[:values].key?('velocity'), true
RbStory.find(2).move_before(RbStory.find(3))
check 'reorder', RbStory.product_backlog(project).map(&:id), [2, 3]
puts 'upgrade verification passed'
