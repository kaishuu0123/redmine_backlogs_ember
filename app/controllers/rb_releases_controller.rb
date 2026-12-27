# Responsible for exposing release CRUD.
class RbReleasesController < RbApplicationController
  include RbCommonHelper
  include RbFormHelper

  def index
    @releases_open = @project.open_releases_by_date
    @releases_closed = @project.closed_releases_by_date
    @releases_multiview = @project.releases_multiview
  end

  def show
    @remaining_story_points = @release.remaining_story_points
    # 直近のスプリントで受け入れたポイントの平均
    @velocity = @project.scrum_statistics.statistics[:values]['velocity']&.round(1)

    @sprints = @release.sprints.to_a
  end

  def new
    @release = RbRelease.new
    @release.project = @project
  end

  def create
    @release = RbRelease.new(release_params)
    @release.project = @project
    if @release.save
      flash[:notice] = l(:notice_successful_create)
      redirect_to :action => 'index', :project_id => @project
    else
      render action: :new
    end
  end

  def edit
    if request.post? and @release.update(release_params)
      flash[:notice] = l(:notice_successful_update)
      redirect_to :controller => 'rb_releases', :action => 'show', :release_id => @release
#    else
#      flash[:notice] = l(:notice_unsuccessful_update)
    end
  end

  def update
    attribs = params.to_unsafe_h.slice('name', 'description', 'status', 'release_start_date', 'release_end_date', 'planned_velocity', 'sharing')
    if attribs.key?('sharing') && !@release.allowed_sharings.include?(attribs['sharing'])
      attribs.delete('sharing')
    end
    if @release.update(attribs)
      render :json => { :release => rb_release_json(@release) }
    else
      rb_validation_errors(@release)
    end
  end

  def destroy
    @release.destroy
    redirect_to :controller => 'rb_releases', :action => 'index', :project_id => @project
  end

  private

  def release_params
    params.require(:release).permit(:name, :description, :status, :release_start_date, :release_end_date, :planned_velocity, :sharing)
  end

end
