
module BacklogsProjectPatch
    def self.included(base) # :nodoc:
      base.extend(ClassMethods)
      base.send(:include, InstanceMethods)

      base.class_eval do
        has_many :releases, -> { order "#{RbRelease.table_name}.release_start_date DESC, #{RbRelease.table_name}.name DESC" }, :class_name => 'RbRelease', :inverse_of => :project, :dependent => :destroy
        has_many :releases_multiview, :class_name => 'RbReleaseMultiview', :dependent => :destroy
        include Backlogs::ActiveRecord::Attributes
      end
    end

    module ClassMethods
    end

    module InstanceMethods

      def scrum_statistics
        ## pretty expensive to compute, so if we're calling this multiple times, return the cached results
        @scrum_statistics ||= Backlogs::Statistics.new(self)
      end

      def open_sprints
        RbSprint.open_sprints(self)
      end

      def closed_sprints
        RbSprint.closed_sprints(self)
      end

      def active_sprint
        if @active_sprint.nil?
          time = (Time.zone ? Time.zone : Time).now
          active_sprints = open_sprints.where("#{RbSprint.table_name}.status = 'open' and not (sprint_start_date is null or effective_date is null) and ? >= sprint_start_date and ? <= effective_date",
            time.end_of_day, time.beginning_of_day
          ).collect{|v| v.becomes(RbSprint) }
          @active_sprint = active_sprints.find{|sprint| sprint.stories.find{|story| story.project_id == id }}
        end

        @active_sprint
      end

      # かんばんのメニューで開くスプリント。期間中のものがなければ、
      # 次に始まるもの、それもなければ終了日がいちばん新しいものを選ぶ
      def board_sprint
        return active_sprint if active_sprint

        sprints = board_sprints
        upcoming = sprints.select { |s| s.sprint_start_date && s.sprint_start_date > User.current.today }
        upcoming.min_by(&:sprint_start_date) || sprints.max_by { |s| s.effective_date || Date.new(0) }
      end

      # かんばんのメニューに並べるスプリント。開始日の順
      def board_sprints
        open_sprints.to_a.select { |s| s.status == 'open' }.
          sort_by { |s| [s.sprint_start_date || Date.new(9999), s.id] }
      end

      def open_releases_by_date
        order = Backlogs.setting[:sprint_sort_order] == 'desc' ? 'DESC' : 'ASC'
        releases.visible.open.
          order("#{RbRelease.table_name}.release_end_date #{order}, #{RbRelease.table_name}.release_start_date #{order}")
      end

      def closed_releases_by_date
        order = Backlogs.setting[:sprint_sort_order] == 'desc' ? 'DESC' : 'ASC'
        releases.visible.closed.
          order("#{RbRelease.table_name}.release_end_date #{order}, #{RbRelease.table_name}.release_start_date #{order}")
      end
    end
end

Project.send(:include, BacklogsProjectPatch) unless Project.included_modules.include? BacklogsProjectPatch
