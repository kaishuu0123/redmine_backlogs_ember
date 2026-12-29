# Base class of all controllers in Redmine Backlogs
class RbApplicationController < ApplicationController
  include RbJsonHelper

  helper :rb_json, :rb_common, :projects, :custom_fields

  before_action :load_project, :authorize, :check_if_plugin_is_configured

  private

  # 並び順 (position) とタスクの木は「読んでから書く」処理なので、同時に実行すると壊れる。
  # around_action にして、書き込みを 1 件ずつ処理する。対象を読み込むのもロックの中になる
  def serialize_writes(&block)
    if Redmine::Database.postgresql?
      Issue.transaction do
        Issue.connection.execute("SELECT pg_advisory_xact_lock(hashtext('redmine_backlogs'))")
        yield
      end
    elsif Redmine::Database.mysql? # MySQL, MariaDB
      Issue.with_advisory_lock!('redmine_backlogs', :timeout_seconds => 30, &block)
    else # SQLite
      yield
    end
  end

  # Loads the project to be used by the authorize filter to
  # determine if User.current has permission to invoke the method in question.
  def load_project
    @project = if params[:sprint_id]
                 load_sprint
                 @sprint.project
               elsif params[:project_id]
                 Project.find(params[:project_id])
               else
                 raise ActiveRecord::RecordNotFound
               end
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  def check_if_plugin_is_configured
    if BacklogsLegacyId.pending?
      logger.error(BacklogsLegacyId.message)
      respond_to do |format|
        format.html { render :template => "backlogs/take_over_required" }
        format.any { head :service_unavailable }
      end
      return
    end

    @settings = Backlogs.settings
    return unless @settings[:story_trackers].blank? || @settings[:task_tracker].blank?

    logger.warn("Redmine Backlogs is not configured (story/task trackers)")
    respond_to do |format|
      format.html { render :template => "backlogs/not_configured" }
      format.any { head :not_found }
    end
  end

  # 対象チケットの所属プロジェクトに対する権限を確認する。
  # URL/パラメータの project_id とは別のプロジェクトのチケットを操作されるのを防ぐ。
  def authorize_issue_action(issue, permission)
    return true if User.current.allowed_to?(permission, issue.project) && (issue.new_record? || issue.visible?)

    render_403
    false
  end

  # ワークフローで許可されていないステータス変更を拒否する
  def status_change_allowed?(issue, status_id)
    return true if status_id.blank? || status_id.to_i == issue.status_id
    return true if issue.new_statuses_allowed_to(User.current).any? { |s| s.id == status_id.to_i }

    rb_error(l(:error_rb_status_not_allowed))
    false
  end

  def load_sprint
    @sprint = RbSprint.find(params[:sprint_id])
  end

end
