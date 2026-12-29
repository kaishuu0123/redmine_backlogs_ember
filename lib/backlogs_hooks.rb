module BacklogsHooks
  # 本体の画面と処理に Backlogs の項目を足す。画面の HTML は app/views/hooks/backlogs にある
  class LayoutHook < Redmine::Hook::ViewListener
    include RbCommonHelper

    # 変更履歴のリリースは、ID ではなく名前で出す
    def helper_issues_show_detail_after_setting(context = {})
      safely(context) do
        detail = context[:detail]
        if detail.prop_key == 'release_id'
          detail.value = release_name(detail.value)
          detail.old_value = release_name(detail.old_value)
        end
        nil
      end
    end

    def view_issues_sidebar_planning_bottom(context = {})
      safely(context) do
        project = context[:project]
        next '' if User.current.anonymous? || !project || !Backlogs.configured?(project)
        next '' unless User.current.allowed_to?(:view_master_backlog, project) || User.current.allowed_to?(:view_taskboards, project)

        context[:controller].send(:render_to_string, :partial => 'backlogs/view_issues_sidebar',
                                                     :locals => { :project => project, :sprint => sidebar_sprint(context) })
      end
    end

    def view_issues_show_details_bottom(context = {})
      safely(context) do
        issue = context[:issue]
        next '' unless Backlogs.configured?(issue.project)

        partial(context, 'issue_details', :issue => issue)
      end
    end

    def view_issues_form_details_bottom(context = {})
      safely(context) do
        issue = context[:issue]
        next '' unless Backlogs.configured?(issue.project)

        with_releases = issue.is_story? && issue.safe_attribute?('release_id') && issue.assignable_releases.any?
        partial(context, 'issue_form',
                :issue => issue, :form => context[:form],
                :release_options => (release_options_for_select(issue.assignable_releases, issue.release) if with_releases),
                :relationship_options => relationship_options,
                :copy_from => context[:controller].params[:copy_from])
      end
    end

    # チケットをコピーするときの「子チケットもコピー」は使わせない (タスクのコピーは専用の欄で選ぶ)
    def view_issues_new_top(context = {})
      return '' unless context[:project]&.module_enabled?('backlogs')

      '<script>document.addEventListener("DOMContentLoaded",function(){var c=document.getElementById("copy_subtasks");if(c){c.checked=false;c.parentNode.style.display="none";}});</script>'.html_safe
    end

    def view_issues_bulk_edit_details_bottom(context = {})
      releases = common_open_releases(context[:issues])
      return '' if releases.empty?

      partial(context, 'bulk_edit', :release_options => release_options_for_select(releases),
                                    :relationship_options => relationship_options)
    end

    def view_issues_context_menu_end(context = {})
      issues = context[:issues]
      releases = common_open_releases(issues)
      return '' if releases.empty?

      partial(context, 'context_menu',
              :issues => issues, :releases => releases, :issue => (issues.first if issues.size == 1),
              :back => context[:back], :can_update => context[:can][:update])
    rescue => e
      # 右クリックメニューは部分的に読み込まれるので、flash は使わない
      Rails.logger.error("Exception in Backlogs view_issues_context_menu_end #{e}")
      ''
    end

    # ロードマップのサイドバーに、ベロシティとその内訳を出す
    def view_layouts_base_sidebar(context = {})
      controller = context[:controller]
      project = context[:project]
      return '' unless controller.is_a?(VersionsController) && controller.action_name == 'index'
      return '' unless project && velocity_visible?(project)

      statistics = project.scrum_statistics
      return '' unless statistics.velocity

      rows = statistics.past_sprints.map { |sprint| [sprint, format_points(statistics.accepted_points(sprint))] }
      partial(context, 'velocity', :velocity => format_points(statistics.velocity), :rows => rows)
    end

    # ロードマップの各バージョンの下に、ストーリーポイントを出す
    def view_projects_roadmap_version_bottom(context = {})
      version = context[:version]
      return '' unless velocity_visible?(version.project)

      stories = RbStory.where(:fixed_version_id => version.id, :tracker_id => RbStory.trackers)
      total = stories.sum(:story_points).to_f
      return '' if total == 0

      done = stories.to_a.select { |s| s.status.backlog(s.tracker) == :success }.sum { |s| s.story_points.to_f }
      partial(context, 'version_points', :done => format_points(done), :total => format_points(total))
    end

    def view_my_account(context = {})
      safely(context) { partial(context, 'my_account', :user => context[:user]) }
    end

    def view_layouts_base_html_head(context = {})
      return '' if Setting.login_required? && !User.current.logged?

      warn_unconfigured(context) if User.current.admin? && !context[:request].session[:backlogs_configured]
      stylesheet_link_tag('redmine_backlogs_ember', :plugin => 'redmine_backlogs_ember')
    end

    def view_timelog_edit_form_bottom(context = {})
      time_entry = context[:time_entry]
      issue = timelog_issue(time_entry)
      return '' unless issue

      safely(context) do
        next '' unless remaining_hours_editable?(issue, time_entry)

        partial(context, 'timelog_remaining_hours', :issue => issue)
      end
    end

    def controller_timelog_edit_before_save(context = {})
      time_entry = context[:time_entry]
      params = context[:params]
      issue = timelog_issue(time_entry)
      return unless issue && params.include?('remaining_hours') && remaining_hours_editable?(issue, time_entry)

      remaining_hours = params[:remaining_hours].tr(',', '.').to_f
      return if remaining_hours == issue.remaining_hours

      issue.journalized_update_attribute(:remaining_hours, remaining_hours) if time_entry.save
    end

    def controller_issues_new_after_save(context = {})
      params = context[:params]
      issue = context[:issue]
      return unless Backlogs.configured?(issue.project) && issue.is_story?

      relate_to_original(issue, params[:link_to_original]) if params[:link_to_original]
      copy_tasks(issue, params[:copy_tasks])
    end

    def controller_issues_edit_before_save(context = {})
      params = context[:params]
      issue = context[:issue]
      return unless issue.is_task? && params.include?(:remaining_hours)

      issue.remaining_hours = Float(params[:remaining_hours], :exception => false)
    end

    private

    # hook の中の失敗で、本体の画面が開けなくならないようにする
    def safely(context)
      yield
    rescue => e
      context[:controller].send(:flash)[:error] = "Backlogs error: #{e.message} (#{e.class})"
      Rails.logger.error("#{e.message} (#{e.class}): #{e.backtrace.join("\n")}")
      ''
    end

    def partial(context, name, locals)
      context[:hook_caller].render(:partial => "hooks/backlogs/#{name}", :locals => locals)
    end

    def release_name(id)
      RbRelease.find_by_id(id)&.name || id
    end

    def sidebar_sprint(context)
      params = context[:controller].params
      case "#{params['controller']}##{params['action']}"
      when 'issues#show'
        issue = Issue.visible.find_by(:id => params['id'])
        issue.fixed_version.becomes(RbSprint) if issue && (issue.is_task? || issue.is_story?) && issue.fixed_version
      when 'issues#index'
        filter = context[:request].session[:issue_query]&.dig(:filters, 'fixed_version_id')
        RbSprint.visible.find_by(:id => filter[:values][0]) if filter && filter[:operator] == '=' && filter[:values].size == 1
      end
    end

    def relationship_options
      RbStory::RELEASE_RELATIONSHIP.map { |v| [l("label_release_relationship_#{v}"), v] }
    end

    # 選んだチケットのすべてのプロジェクトで使える、開いているリリース
    def common_open_releases(issues)
      issues.filter_map(&:project).uniq.map { |p| p.releases.open.to_a }.reduce(:&) || []
    end

    def velocity_visible?(project)
      project.module_enabled?('backlogs') && Backlogs.configured?(project) &&
        User.current.allowed_to?(:view_master_backlog, project)
    end

    def format_points(points)
      points.round(1).to_s.sub(/\.0\z/, '')
    end

    def warn_unconfigured(context)
      session = context[:request].session
      session[:backlogs_configured] = Backlogs.configured?
      # 引き継ぎ前は、画面側で引き継ぎの案内を出す
      return if session[:backlogs_configured] || BacklogsLegacyId.pending?

      context[:controller].send(:flash)[:error] = l(:label_backlogs_unconfigured,
        :administration => l(:label_administration), :plugins => l(:label_plugins), :configure => l(:button_configure))
    end

    # 作業時間の画面で残り時間を扱う対象のチケット (扱わない場合は nil)
    def timelog_issue(time_entry)
      return if time_entry[:issue_id].blank? || Backlogs.setting[:timelog_from_taskboard] != 'enabled'

      issue = Issue.find_by(:id => time_entry[:issue_id])
      issue if issue && Backlogs.configured?(issue.project)
    end

    def remaining_hours_editable?(issue, time_entry)
      issue.is_task? && User.current.allowed_to?(:update_remaining_hours, time_entry.project)
    end

    def relate_to_original(issue, original_id)
      IssueRelation.new(:issue_from_id => Integer(original_id), :relation_type => IssueRelation::TYPE_RELATES).tap do |relation|
        relation.issue_to_id = issue.id
        relation.save
      end
    end

    # value は "open:ストーリーの ID" か "all:ストーリーの ID"
    def copy_tasks(issue, value)
      mode, id = value.to_s.match(/\A(open|all):(\d+)\z/)&.captures
      return unless mode

      story = RbStory.visible.find_by(:id => id)
      return unless story

      # 見えないタスクや、作れないプロジェクトへの複製はしない
      tasks = story.tasks.visible.to_a.select { |task| User.current.allowed_to?(:add_issues, task.project) }
      tasks.reject! { |task| task.reload.closed? } if mode == 'open'

      tasks.each do |task|
        copy = Issue.new
        copy.copy_from(task)
        copy.parent_issue_id = issue.id
        copy.position = nil # 新しい position を割り当てる
        copy.save!
      end
    end
  end
end
