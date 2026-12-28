module BacklogsVersionPatch
    def self.included(base) # :nodoc:
      base.class_eval do
        include Backlogs::ActiveRecord::Attributes
      end
    end
end

Version.send(:include, BacklogsVersionPatch) unless Version.included_modules.include? BacklogsVersionPatch
