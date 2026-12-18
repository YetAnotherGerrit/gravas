module Api
  module V1
    module Projects
      class AdminsController < BaseController
        include ApiJson
        include ProjectScoped
        before_action :require_login!
        before_action :set_project
        before_action :require_project_admin!, except: :index

        def index
          render json: { admins: @project.admins.order(:id).map { user_json(it) } }
        end

        # Adds an admin by forge handle ("github.com:octocat") or user id.
        def create
          user = find_user
          return render_error(:user_not_found, :unprocessable_content) unless user

          @project.memberships.find_or_create_by!(user:) { it.role = "admin" }
          audit!("project.admin_added", subject: @project, user_id: user.id)
          render json: { admins: @project.admins.order(:id).map { user_json(it) } }, status: :created
        end

        def destroy
          membership = @project.memberships.admins.find_by!(user_id: params[:id])
          return render_error(:last_admin, :unprocessable_content) if @project.memberships.admins.count <= 1

          membership.destroy!
          audit!("project.admin_removed", subject: @project, user_id: membership.user_id)
          head :no_content
        end

        private

        def find_user
          return User.active.find_by(id: params[:user_id]) if params[:user_id].present?

          host, login = params.require(:handle).to_s.strip.split(":", 2)
          return unless host && login
          Identity.joins(:forge_instance).where("LOWER(identities.login) = ?", login.downcase)
            .find { it.forge_instance.host.casecmp?(host) }&.user
        end
      end
    end
  end
end
