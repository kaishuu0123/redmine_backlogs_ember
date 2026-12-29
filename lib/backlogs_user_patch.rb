module BacklogsUserPatch
  def backlogs_preference
    @backlogs_preference ||= BacklogsPreference.new(self)
  end
end

User.include(BacklogsUserPatch)
