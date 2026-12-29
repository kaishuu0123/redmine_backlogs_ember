require 'date'

class RbTask < Issue

  def self.tracker
    task_tracker = Backlogs.setting[:task_tracker]
    return nil if task_tracker.blank?
    return Integer(task_tracker)
  end

  def self.tracker?(tracker_id)
    self.tracker == tracker_id.to_i
  end

  # unify api between story and task. FIXME: remove this when merging to tracker-free-tasks
  # required for RbServerVariablesHelper.workflow_transitions
  def self.trackers(options = {})
    options = {:type => options} if options.is_a?(Symbol)

    # somewhere early in the initialization process during first-time migration this gets called when the table doesn't yet exist
    trackers = [self.tracker]

    begin
      trackers = Tracker.where(id: trackers)
    rescue ActiveRecord::RecordNotFound => e
      trackers = nil
    end
    trackers = trackers & options[:project].trackers if options[:project]
    trackers = trackers.sort_by { |t| [t.position] }

    case options[:type]
      when :trackers    then return trackers
      when :array, nil  then return trackers.collect{|t| t.id}
      when :string      then return trackers.collect{|t| t.id.to_s}.join(',')
      else                   raise "Unexpected return type #{options[:type].inspect}"
    end
  end

  def self.rb_safe_attributes(params, project_id = params[:project_id])
    if Issue.const_defined? "SAFE_ATTRIBUTES"
      safe_attributes_names = RbTask::SAFE_ATTRIBUTES
    else
      safe_attributes_names = Issue.new(
        :project_id=>project_id # required to verify "safeness"
      ).safe_attribute_names
    end
    attribs = params.select {|k,v| safe_attributes_names.include?(k) }
    # lft and rgt fields are handled by acts_as_nested_set
    attribs = attribs.select{|k,v| k != 'lft' and k != 'rgt' }
    attribs = attribs.to_enum.to_h if attribs.is_a?(Array)
    return attribs
  end

  def self.create_with_relationships(params, user_id, project_id)
    attribs = rb_safe_attributes(params, project_id)

    attribs['author_id'] = user_id
    attribs['tracker_id'] = RbTask.tracker
    attribs['project_id'] = project_id

    attribs = attribs.to_enum.to_h
    task = RbTask.new(attribs)
    if params['parent_issue_id']
      parent = Issue.find(params['parent_issue_id'])
      task.start_date = parent.start_date
    end
    task.save!

    task.move_before params['next']
    task.time_entry_add(params)

    return task
  end

  def update_with_relationships(params)
    time_entry_add(params)

    attribs = RbTask.rb_safe_attributes(params, self.project_id)

    if result = self.journalized_update_attributes(attribs)
      move_before params[:next] if params.has_key?(:next)

      if params.has_key?(:remaining_hours)
        begin
          self.remaining_hours = Float(params[:remaining_hours].to_s.gsub(',', '.'))
        rescue ArgumentError, TypeError
          Rails.logger.warn "#{params[:remaining_hours]} is wrong format for remaining hours."
        end
        sprint_start = self.story.fixed_version.becomes(RbSprint).sprint_start_date if self.story
        self.estimated_hours = self.remaining_hours if (sprint_start == nil) || (Date.today < sprint_start)
        save
      end

      result
    else
      false
    end
  end

  # assumes the task is already under the same story as 'id'
  def move_before(id)
    id = nil if id.respond_to?('blank?') && id.blank?
    if id.nil?
      sib = self.siblings
      move_to_right_of sib[-1] if sib.any?
    else
      move_to_left_of Issue.find(id)
    end
  end

  def time_entry_add(params)
    # Will also save time entry if only comment is filled, hours will default to 0. We don't want the user
    # to loose a precious comment if hours is accidently left blank.
    if (!params[:time_entry_hours].blank? || !params[:time_entry_comments].blank?) && User.current.allowed_to?(:log_time, self.project)
      @time_entry = TimeEntry.new(:issue => self, :project => self.project)
      # Make sure user has permission to edit time entries to allow
      # logging time for other users. Use current user in case none is selected
      if User.current.allowed_to?(:edit_time_entries, self.project) && params[:time_entry_user_id].to_i != 0
        @time_entry.user_id = params[:time_entry_user_id]
      else
        # Otherwise log time for current user
        @time_entry.user_id = User.current.id
      end
      if !params[:time_entry_spent_on].blank?
        @time_entry.spent_on = params[:time_entry_spent_on]
      else
        @time_entry.spent_on = Date.today
      end
      @time_entry.hours = params[:time_entry_hours].to_s.gsub(',', '.').to_f
      @time_entry.author = User.current
      # Choose default activity
      # If default is not defined first activity will be chosen
      if default_activity = TimeEntryActivity.default
        @time_entry.activity_id = default_activity.id
      else
        @time_entry.activity_id = TimeEntryActivity.first.id
      end
      @time_entry.comments = params[:time_entry_comments]
      self.time_entries << @time_entry
    end
  end
end
