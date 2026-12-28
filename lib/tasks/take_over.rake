namespace :redmine do
  namespace :backlogs do
    desc "Take over the records of the plugin installed as redmine_backlogs (run before redmine:plugins:migrate)"
    task :take_over => :environment do
      count = BacklogsLegacyId.take_over!
      if count.zero?
        puts "Nothing to take over."
      else
        puts "Took over #{count} migration records and the plugin settings."
        puts "Next: bin/rails redmine:plugins:migrate RAILS_ENV=#{Rails.env}"
      end
    end
  end
end
