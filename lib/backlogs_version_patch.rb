module BacklogsVersionPatch
  extend ActiveSupport::Concern

  included do
    include Backlogs::ActiveRecord::Attributes
  end
end

Version.include(BacklogsVersionPatch)
