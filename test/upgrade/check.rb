def check(label, actual, expected)
  abort "NG #{label}: expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
  puts "ok #{label}"
end

Setting.clear_cache
project = Project.find(1)
User.current = User.find_by!(:admin => true)

check 'migrated', Backlogs.migrated?, true
check 'no old records', BacklogsLegacyId.pending?, false
check 'settings moved', Setting.where(:name => %w(plugin_redmine_backlogs plugin_redmine_backlogs_ember)).pluck(:name), ['plugin_redmine_backlogs_ember']
check 'configured', Backlogs.configured?(project), true
check 'issue count', Issue.count, 4
check 'story points', Issue.where(:id => [1, 2, 3]).order(:id).pluck(:story_points), [5.0, 3.0, 2.0]
check 'positions kept', Issue.order(:id).pluck(:position), [200, 300, 100, 400]
check 'product backlog order', RbStory.product_backlog(project).map(&:id), [3, 2]
check 'sprint backlog', RbSprint.find(1).stories.map(&:id), [1]
# リリース機能は外したが、旧プラグインのデータは DB に残す
check 'release', ActiveRecord::Base.connection.select_value('SELECT name FROM releases WHERE id = 1'), 'Release 2014'
check 'story release_id', Issue.find(1).read_attribute(:release_id), 1
check 'history tables dropped', %w(rb_issue_history rb_sprint_burndown).map { |t| ActiveRecord::Base.connection.table_exists?(t) }, [false, false]
check 'user preference', User.current.backlogs_preference[:task_color], '#AABBCC'
check 'project settings kept', ActiveRecord::Base.connection.select_value('select count(*) from rb_project_settings').to_i, 1

# 過去スプリントのベロシティが計算でき、書き込みもできる
RbStory.find(1).journalized_update_attributes!(:status_id => IssueStatus.where(:is_closed => true).first.id)
check 'velocity', !project.scrum_statistics.velocity.nil?, true
RbStory.find(2).move_before(RbStory.find(3))
check 'reorder', RbStory.product_backlog(project).map(&:id), [2, 3]
puts 'upgrade verification passed'
