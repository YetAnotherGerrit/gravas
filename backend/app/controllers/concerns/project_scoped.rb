module ProjectScoped
  extend ActiveSupport::Concern

  private

  def set_project
    @project = Project.find_by!(slug: params[:project_slug] || params[:slug])
  end

  def require_project_admin!
    render_error :forbidden, :forbidden unless @project.admin?(current_user)
  end
end
