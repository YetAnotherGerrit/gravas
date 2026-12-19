module Api
  module V1
    class ProjectsController < BaseController
      include ApiJson
      include ProjectScoped
      before_action :require_login!, except: :show
      before_action :require_instance_admin!, only: :create
      before_action :set_project, only: %i[show update destroy]
      before_action :require_project_admin!, only: %i[update destroy]

      # All projects for instance admins; everyone else gets the projects they
      # take part in. With ?mine=1 instance admins get only theirs too (home
      # page and project switcher).
      def index
        all = current_user.instance_admin? && params[:mine].blank?
        projects = all ? Project.all : Project.involving(current_user)
        projects = projects.includes(:project_repositories, :boards).order(:name)
        render json: { projects: projects.map { project_json(it) } }
      end

      # The project's landing page, also without login: there it lists the
      # boards with a public ranking.
      def show
        render json: { project: project_json(@project, detail: true) }
      end

      # Instance admins create projects and become their first admin; they can
      # then add the real admins. Adding repositories requires admin rights on
      # them at the forge.
      def create
        project = Project.new(project_params.merge(created_by: current_user))
        Project.transaction do
          project.save!
          project.memberships.create!(user: current_user, role: "admin")
        end
        audit!("project.created", subject: project, slug: project.slug)
        render json: { project: project_json(project, detail: true) }, status: :created
      rescue ActiveRecord::RecordInvalid
        render_validation_errors(project)
      end

      def update
        if @project.update(project_params.except(:slug))
          if @project.saved_change_to_voter_policy?
            audit!("project.voter_policy", subject: @project, voter_policy: @project.voter_policy)
            Board.request_recompute(@project.board_ids, wait: 0)
          end
          render json: { project: project_json(@project, detail: true) }
        else
          render_validation_errors(@project)
        end
      end

      def destroy
        @project.destroy!
        audit!("project.deleted", slug: @project.slug, name: @project.name)
        head :no_content
      end

      private

      def project_params
        params.require(:project).permit(:name, :slug, :description, :revote_after_days,
          voter_policy: %i[mode min_account_age_days])
      end
    end
  end
end
