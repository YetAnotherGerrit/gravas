module Api
  module V1
    module Projects
      # The invite list for projects whose voter rule is "invited only".
      class InvitesController < BaseController
        include ProjectScoped

        before_action :require_login!
        before_action :set_project
        before_action :require_project_admin!

        def index
          render json: invites_json
        end

        # POST { handle: "github.com:octocat" }
        def create
          host, login = params.require(:handle).to_s.strip.split(":", 2)
          forge = ForgeInstance.all.find { it.host.casecmp?(host.to_s) } if host.present?
          return render_error(:unknown_forge, :unprocessable_content) unless forge && login.present?

          invite = @project.invites.new(forge_instance: forge, login:, added_by: current_user, created_at: Time.current)
          return render_validation_errors(invite) unless invite.save

          audit!("project.voter_invited", subject: @project, handle: invite.handle)
          recompute
          render json: invites_json, status: :created
        end

        def destroy
          invite = @project.invites.find(params[:id])
          invite.destroy!
          audit!("project.voter_uninvited", subject: @project, handle: invite.handle)
          recompute
          render json: invites_json
        end

        private

        def recompute
          Board.request_recompute(@project.board_ids, wait: 0) if @project.policy.mode == "invited"
        end

        def invites_json
          { invites: @project.invites.includes(:forge_instance).order(:login).map { { id: it.id, handle: it.handle } } }
        end
      end
    end
  end
end
