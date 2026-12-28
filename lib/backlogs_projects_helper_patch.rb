
module BacklogsProjectsHelperPatch
    def project_settings_tabs
      tabs = super
      tabs << {:name => 'backlogs',
        :action => :manage_project_backlogs,
        :partial => 'backlogs/project_settings',
        :label => :label_backlogs
      } if @project.module_enabled?('backlogs') and Backlogs.setting[:sharing_enabled] and 
           User.current.allowed_to?(:configure_backlogs, nil, :global=>true)
      return tabs
    end

end

ProjectsHelper.prepend(BacklogsProjectsHelperPatch) unless ProjectsHelper.include?(BacklogsProjectsHelperPatch)
