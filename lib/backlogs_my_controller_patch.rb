module BacklogsMyControllerPatch
  extend ActiveSupport::Concern

  included do
    after_action :save_backlogs_preferences, :only => :account
  end

  def save_backlogs_preferences
    return unless request.put? && flash[:notice] == l(:notice_account_updated)

    color = params.dig(:backlogs, :task_color).to_s
    if color.empty? || color.match?(/^#\h{6}$/)
      User.current.backlogs_preference[:task_color] = color
    else
      flash[:notice] = "Invalid task color code #{color}"
    end
  end
end

MyController.include(BacklogsMyControllerPatch)
