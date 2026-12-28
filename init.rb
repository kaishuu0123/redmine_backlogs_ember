require 'redmine'

Redmine::Plugin.register :redmine_backlogs_ember do
  requires_redmine :version_or_higher => '7.0'
  name 'Redmine Backlogs Ember'
  author "friflaj,Mark Maglana,John Yani,mikoto20000,Frank Blendinger,Bo Hansen,stevel,Patrick Atamaniuk"
  description 'A plugin for agile teams'
  version 'v2.0.0'

  settings :default => {
                         :story_trackers            => nil,
                         :default_story_tracker     => nil,
                         :task_tracker              => nil,
                         :story_close_status_id     => '0',
                         :story_points              => "1,2,4,8,16",
                         :show_project_name         => nil,
                         :show_priority             => nil,
                         :new_story_position        => 'top',
                         :autorefresh_wait          => '10000'
                       },
           :partial => 'backlogs/settings'

  project_module :backlogs do
    # SYNTAX: permission :name_of_permission, { :controller_name => [:action1, :action2] }

    # Master backlog permissions
    permission :reset_sprint,         {
                                        :rb_sprints           => :reset
                                      }
    permission :configure_backlogs,   { :rb_project_settings => :project_settings }
    permission :view_master_backlog,  {
                                        :rb_master_backlogs => [:show, :data, :closed_sprints],
                                        :rb_stories         => :tooltip,
                                        :rb_queries         => [:show, :impediments]
                                      }

    permission :view_releases,        {
                                        :rb_releases => [:index, :show]
                                      }

    permission :view_taskboards,      {
                                        :rb_taskboards => [:current, :show, :data],
                                        :rb_queries    => :impediments,
                                        :rb_stories    => :tooltip
                                      }

    # Release permissions
    permission :modify_releases,      {
                                        :rb_releases => [:new, :create, :edit, :update, :destroy],
                                        :rb_releases_multiview => [:new, :show, :edit, :destroy]
                                      }

    # Sprint permissions
    # :show_sprints and :list_sprints are implicit in :view_master_backlog permission
    permission :create_sprints,      { :rb_sprints => :create }
    permission :update_sprints,      {
                                        :rb_sprints => [:update, :close]
                                      }

    # Story permissions
    # :show_stories and :list_stories are implicit in :view_master_backlog permission
    permission :create_stories,         { :rb_stories => :create }
    permission :update_stories,         { :rb_stories => :update }

    # Task permissions
    # :show_tasks and :list_tasks are implicit in :view_sprints
    permission :create_tasks,           { :rb_tasks => :create }
    permission :update_tasks,           { :rb_tasks => :update }

    permission :update_remaining_hours, { :rb_tasks => :update }

    # Impediment permissions
    # :show_impediments and :list_impediments are implicit in :view_sprints
    permission :create_impediments,     { :rb_impediments => :create }
    permission :update_impediments,     { :rb_impediments => :update }

    permission :subscribe_to_calendars,  { :rb_calendars  => :ical }
  end

  menu :project_menu, :rb_master_backlogs, { controller: :rb_master_backlogs, action: :show }, caption: :label_backlogs, after: :roadmap, param: :project_id, if: Proc.new { Backlogs.configured? }
  menu :project_menu, :rb_taskboards, { controller: :rb_taskboards, action: :current }, caption: Proc.new {|project| BacklogsBoardMenu.caption(project) }, after: :rb_master_backlogs, param: :project_id, if: Proc.new {|project| Backlogs.configured? && project&.board_sprint },
    children: Proc.new {|project| BacklogsBoardMenu.items(project) }
  menu :project_menu, :rb_releases, { controller: :rb_releases, action: :index }, caption: :label_release_plural, after: :rb_taskboards, param: :project_id, if: Proc.new { Backlogs.configured? }

end

# init.rb は Redmine の PluginLoader により to_prepare の中で読み込まれる。
# plugin の lib/ と app/ は Zeitwerk の管理下なので require はせず、定数を参照して
# 自動読み込みさせる (各パッチファイルは末尾で対象クラスへ自身を組み込む)。
# development のリロード時にもパッチが再適用される。
[
  'Backlogs::ActiveRecord::ListWithGaps',
  'Backlogs',
  'BacklogsNestedSetPatch',
  'BacklogsIssuePatch',
  'BacklogsIssueStatusPatch',
  'BacklogsTrackerPatch',
  'BacklogsVersionPatch',
  'BacklogsProjectPatch',
  'BacklogsUserPatch',
  'BacklogsCustomFieldPatch',
  'BacklogsIssueQueryPatch',
  'BacklogsTimeReportPatch',
  'BacklogsMyControllerPatch',
  'BacklogsIssuesControllerPatch',
  'BacklogsProjectsHelperPatch',
  'BacklogsHooks'
].each(&:constantize)

# 旧 ID の記録が残ったまま起動した場合は、ログに引き継ぎ方を出す (DB がまだない場合は何もしない)
begin
  Rails.logger.error(BacklogsLegacyId.message) if BacklogsLegacyId.pending?
rescue ActiveRecord::ActiveRecordError
end

manage_versions = Redmine::AccessControl.permission(:manage_versions)
manage_versions.actions << 'rb_sprints/close_completed' unless manage_versions.actions.include?('rb_sprints/close_completed')
