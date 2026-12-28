module BacklogsHooks
    class LayoutHook < Redmine::Hook::ViewListener
      include RbCommonHelper
      include ContextMenusHelper

      # this ought to be view_issues_sidebar_queries_bottom, but
      # the entire queries toolbar is disabled if you don't have
      # custom queries

      def exception(context, ex)
        context[:controller].send(:flash)[:error] = "Backlogs error: #{ex.message} (#{ex.class})"
        Rails.logger.error "#{ex.message} (#{ex.class}): " + ex.backtrace.join("\n")
      end

      def helper_issues_show_detail_after_setting(context={ })
      	begin
          if context[:detail].prop_key == 'release_id'
            r = RbRelease.find_by_id(context[:detail].value)
            context[:detail].value = r.name unless r.nil? || r.name.nil?

            r = RbRelease.find_by_id(context[:detail].old_value)
            context[:detail].old_value = r.name unless r.nil? || r.name.nil?
          end
        rescue => e
          exception(context, e)
          return ''
        end
      end

      def view_issues_sidebar_planning_bottom(context={ })
        begin
          project = context[:project]
          return '' if User.current.anonymous? || !project || !Backlogs.configured?(project)
          return '' unless User.current.allowed_to?(:view_master_backlog, project) ||
                           User.current.allowed_to?(:view_taskboards, project)

          context[:controller].send(:render_to_string, {
            :partial => 'backlogs/view_issues_sidebar',
            :locals => { :project => project, :sprint => sidebar_sprint(context) } })
        rescue => e
          exception(context, e)
          return ''
        end
      end

      def sidebar_sprint(context)
        params = context[:controller].params
        case "#{params['controller']}##{params['action']}"
        when 'issues#show'
          issue = Issue.visible.find_by(:id => params['id'])
          issue.fixed_version.becomes(RbSprint) if issue && (issue.is_task? || issue.is_story?) && issue.fixed_version
        when 'issues#index'
          q = context[:request].session[:issue_query]
          filter = q && q[:filters] && q[:filters]['fixed_version_id']
          if filter && filter[:operator] == '=' && filter[:values].size == 1
            RbSprint.visible.find_by(:id => filter[:values][0])
          end
        end
      end

      def view_issues_show_details_bottom(context={ })
        begin
          issue = context[:issue]

          return '' unless Backlogs.configured?(issue.project)

          snippet = ''

          project = context[:project]

          if issue.is_story?
            snippet += "<tr><th>#{l(:field_story_points)}</th><td>#{RbStory.find(issue.id).points_display}</td>"
            unless issue.remaining_hours.nil?
              snippet += "<th>#{l(:field_remaining_hours)}</th><td>#{l_hours(issue.remaining_hours)}</td>"
            end
            snippet += "</tr>"
            vbe = issue.velocity_based_estimate
            snippet += "<tr><th>#{l(:field_velocity_based_estimate)}</th><td>#{vbe ? vbe.to_s + ' days' : '-'}</td></tr>"

            unless issue.release_id.nil?
              release = RbRelease.find(issue.release_id)
              snippet += "<tr><th>#{l(:field_release)}</th><td>#{link_to(release.name, url_for({:controller => 'rb_releases', :action => 'show', :release_id => release}))}</td>"
              relation_translate = l("label_release_relationship_#{RbStory.find(issue.id).release_relationship}")
              snippet += "<th>#{l(:field_release_relationship)}</th><td>#{relation_translate}</td></tr>"
            end
          end

          if issue.is_task? && User.current.allowed_to?(:update_remaining_hours, project) != nil
            snippet += "<tr><th>#{l(:field_remaining_hours)}</th><td>#{issue.remaining_hours}</td></tr>"
          end

          return snippet
        rescue => e
          exception(context, e)
          return ''
        end
      end

      def view_issues_form_details_bottom(context={ })
        begin
          snippet = ''
          issue = context[:issue]

          return '' unless Backlogs.configured?(issue.project)

          #project = context[:project]

          #developers = project.members.select {|m| m.user.allowed_to?(:log_time, project)}.collect{|m| m.user}
          #developers = select_tag("time_entry[user_id]", options_from_collection_for_select(developers, :id, :name, User.current.id))
          #developers = developers.gsub(/\n/, '')

          if issue.is_story?
            snippet += '<p>'
            #snippet += context[:form].label(:story_points)
            if Backlogs.setting[:story_points].blank?
              snippet += context[:form].text_field(:story_points, :size => 3)
            else
              snippet += context[:form].select(:story_points, options_for_select(Backlogs.setting[:story_points].split(',').map(&:to_f), issue.story_points.try(:to_f).try(:to_s)), include_blank: true)
            end
            snippet += '</p>'

            if issue.safe_attribute?('release_id') && issue.assignable_releases.any?
              snippet += '<div class="splitcontentleft"><p>'
              snippet += context[:form].select :release_id, release_options_for_select(issue.assignable_releases, issue.release), :include_blank => true
              snippet += '</p></div>'
              snippet += '<div class="splitcontentright"><p>'
              snippet += context[:form].select :release_relationship, RbStory::RELEASE_RELATIONSHIP.collect{|v|
                [ l("label_release_relationship_#{v}"), v] }

              snippet += '</p></div>'
            end
          end

          params = context[:controller].params
          if issue.is_story? && params[:copy_from]
            snippet += "<p><label for='link_to_original'>#{l(:rb_label_link_to_original)}</label>"
            snippet += "#{check_box_tag('link_to_original', params[:copy_from], true)}</p>"

            snippet += "<p><label>#{l(:rb_label_copy_tasks)}</label>"
            snippet += "#{radio_button_tag('copy_tasks', 'open:' + params[:copy_from], false)} #{l(:rb_label_copy_tasks_open)}<br />"
            snippet += "#{radio_button_tag('copy_tasks', 'none', true)} #{l(:rb_label_copy_tasks_none)}<br />"
            snippet += "#{radio_button_tag('copy_tasks', 'all:' + params[:copy_from], false)} #{l(:rb_label_copy_tasks_all)}</p>"
          end

          if issue.is_task? && !issue.new_record?
            snippet += "<p><label for='remaining_hours'>#{l(:field_remaining_hours)}</label>"
            snippet += text_field_tag('remaining_hours', issue.remaining_hours, :size => 3)
            snippet += '</p>'
          end

          return snippet
        rescue => e
          exception(context, e)
          return ''
        end
      end

      def view_issues_new_top(context = {})
        project = context[:project]
        return '' unless project&.module_enabled?('backlogs')
        return '<script>document.addEventListener("DOMContentLoaded",function(){var c=document.getElementById("copy_subtasks");if(c){c.checked=false;c.parentNode.style.display="none";}});</script>'.html_safe
      end

      def view_issues_bulk_edit_details_bottom(context={ })
        issues = context[:issues]
        projects = issues.collect(&:project).compact.uniq
        return if projects.size == 0
        releases = projects.map {|p| p.shared_releases.open}.reduce(:&)
        return if releases.size == 0

        snippet = ''
        snippet += "<p>
          <label for='issue_release_id'>#{ l(:field_release)}</label>
          #{ select_tag('issue[release_id]', content_tag('option', l(:label_no_change_option), :value => '') +
                                   content_tag('option', l(:label_none), :value => 'none') +
                                   release_options_for_select(releases)) }
          </p>"
        snippet += "<p>
          <label for='issue_release_relationship'>#{ l(:field_release_relationship)}</label>"
        snippet += select_tag 'issue[release_relationship]',
                     options_for_select([[l(:label_no_change_option),'']] +
                       RbStory::RELEASE_RELATIONSHIP.collect{|v|
                        [l("label_release_relationship_#{v}"), v] } )
        snippet += "</p>"
      end

      def view_issues_context_menu_end(context={ })
        begin
          issues = context[:issues]
          issue = nil
          issue = issues.first if issues.size == 1
          projects = issues.collect(&:project).compact.uniq
          return if projects.size == 0
          releases = projects.map {|p| p.shared_releases.open}.reduce(:&)
          return if releases.size == 0
          snippet='
            <li class="folder">
              <a href="#" class="submenu">'+ l(:field_release) + '</a>
              <ul>'
          releases.each do |s|
              snippet += '<li>' +
                context_menu_link(s.name,
                                  bulk_update_issues_path(:ids => issues, :issue => {:release_id => s}, :back_url => context[:back]),
                                  :method => :post,
                                  :selected => (issue && s == issue.release),
                                  :disabled => !context[:can][:update])+
              '</li>'
          end
          snippet += '<li>' +
                context_menu_link(l(:label_none),
                                  bulk_update_issues_path(:ids => issues, :issue => {:release_id => 'none'}, :back_url => context[:back]),
                                  :method => :post,
                                  :selected => (issue && issue.release.nil?),
                                  :disabled => !context[:can][:update])+
            '</li>'
          snippet += '
              </ul>
            </li>'
        rescue => e
          Rails.logger.error("Exception in Backlogs view_issues_context_menu_end #{e}")#exception(context, e)
          return ''
        end
      end

      # ロードマップのサイドバーに、ベロシティとその内訳を出す
      def view_layouts_base_sidebar(context={})
        controller = context[:controller]
        project = context[:project]
        return '' unless controller.is_a?(VersionsController) && controller.action_name == 'index'
        return '' unless project && velocity_visible?(project)

        statistics = project.scrum_statistics
        return '' unless statistics.velocity

        rows = statistics.past_sprints.map do |sprint|
          content_tag(:li, safe_join([link_to(sprint.name, version_path(sprint.id)), " #{format_points(statistics.accepted_points(sprint))} pt"]))
        end
        content_tag(:div,
                    safe_join([content_tag(:h3, l(:label_velocity)),
                               content_tag(:p, safe_join([content_tag(:strong, "#{format_points(statistics.velocity)} pt"),
                                                          tag.br, l(:text_rb_velocity, :count => rows.size)])),
                               content_tag(:ul, safe_join(rows))]),
                    :class => 'rb-velocity')
      end

      # ロードマップの各バージョンの下に、ストーリーポイントを出す
      def view_projects_roadmap_version_bottom(context={})
        version = context[:version]
        return '' unless velocity_visible?(version.project)

        stories = RbStory.where(:fixed_version_id => version.id, :tracker_id => RbStory.trackers)
        total = stories.sum(:story_points).to_f
        return '' if total == 0

        done = stories.to_a.select { |s| s.status.backlog(s.tracker) == :success }.sum { |s| s.story_points.to_f }
        content_tag(:p, l(:label_rb_version_points, :done => format_points(done), :total => format_points(total)), :class => 'rb-version-points')
      end

      def velocity_visible?(project)
        project.module_enabled?('backlogs') && Backlogs.configured?(project) &&
          User.current.allowed_to?(:view_master_backlog, project)
      end

      def format_points(points)
        points.round(1).to_s.sub(/\.0\z/, '')
      end

      def view_my_account(context={ })
        begin
          return %{
            </fieldset>
            <fieldset class="box tabular">
            <h3>#{l(:label_backlogs)}</h3>
            <p>
              #{label :backlogs, l(:field_task_color)}
              #{text_field :backlogs, :task_color, :value => context[:user].backlogs_preference[:task_color]}
            </p>
          }
        rescue => e
          exception(context, e)
          return ''
        end
      end

      def controller_issues_new_after_save(context={ })
        params = context[:params]
        issue = context[:issue]

        return unless Backlogs.configured?(issue.project)

        if issue.is_story?
          if params[:link_to_original]
            rel = IssueRelation.new

            rel.issue_from_id = Integer(params[:link_to_original])
            rel.issue_to_id = issue.id
            rel.relation_type = IssueRelation::TYPE_RELATES
            rel.save
          end

          if params[:copy_tasks] =~ /^[a-z]+:[0-9]+$/
            action, id = *(params[:copy_tasks].split(/:/))

            story = RbStory.find(Integer(id))

            if action != 'none'
              case action
                when 'open'
                  tasks = story.tasks.select{|t| !t.reload.closed?}
                when 'none'
                  tasks = []
                when 'all'
                  tasks = story.tasks
                else
                  raise "Unexpected value #{params[:copy_tasks]}"
              end

              tasks.each {|t|
                nt = Issue.new
                nt.copy_from(t)
                nt.parent_issue_id = issue.id
                nt.position = nil # will assign a new position
                nt.save!
              }
            end
          end
        end
      end

      def controller_issues_edit_before_save(context={ })
        params = context[:params]
        issue = context[:issue]

        if issue.is_task? && params.include?(:remaining_hours)
          begin
            issue.remaining_hours = Float(params[:remaining_hours])
          rescue ArgumentError, TypeError
            issue.remaining_hours = nil
          end
        end
      end

      def view_layouts_base_html_head(context={})
        return '' if Setting.login_required? && !User.current.logged?

        if User.current.admin? && !context[:request].session[:backlogs_configured]
          context[:request].session[:backlogs_configured] = Backlogs.configured?
          unless context[:request].session[:backlogs_configured]
            context[:controller].send(:flash)[:error] = l(:label_backlogs_unconfigured, {:administration => l(:label_administration), :plugins => l(:label_plugins), :configure => l(:button_configure)})
          end
        end

        stylesheet_link_tag('redmine_backlogs', :plugin => 'redmine_backlogs')
      end

      def view_timelog_edit_form_bottom(context={ })
        time_entry = context[:time_entry]
        return '' if time_entry[:issue_id].blank?

        issue = Issue.find(context[:time_entry].issue_id)
        return '' unless Backlogs.configured?(issue.project) &&
                         Backlogs.setting[:timelog_from_taskboard]=='enabled'
        snippet=''

        begin
          if issue.is_task? && User.current.allowed_to?(:update_remaining_hours, time_entry.project) != nil
            remaining_hours = issue.remaining_hours
            snippet += "<p><label for='remaining_hours'>#{l(:field_remaining_hours)}</label>"
            snippet += text_field_tag('remaining_hours', remaining_hours, :size => 6)
            snippet += '</p>'
          end
          return snippet
        rescue => e
          exception(context, e)
          return ''
        end

      end

      def controller_timelog_edit_before_save(context={ })
        time_entry = context[:time_entry]
        return '' if time_entry[:issue_id].blank?

        params = context[:params]

        issue = Issue.find(time_entry.issue_id)
        return unless Backlogs.configured?(issue.project) &&
                      Backlogs.setting[:timelog_from_taskboard]=='enabled'

        if issue.is_task? && User.current.allowed_to?(:update_remaining_hours, time_entry.project) != nil
          if params.include?("remaining_hours")
            remaining_hours = params[:remaining_hours].gsub(',','.').to_f
            if remaining_hours != issue.remaining_hours
              issue.journalized_update_attribute(:remaining_hours, remaining_hours) if time_entry.save
            end
          end
        end
      end

    end
end
