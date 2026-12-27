class RbReleaseMultiview < ActiveRecord::Base
  self.table_name = 'rb_releases_multiview'

  belongs_to :project

  serialize :release_ids, coder: YAML
  validates_presence_of :project_id, :name
  validates_length_of :name, :maximum => 64

  include Backlogs::ActiveRecord::Attributes

  def releases
    RbRelease.where(id: self.release_ids)
            .order("release_end_date ASC, release_start_date ASC").all
  end
end
