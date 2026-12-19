module Api
  module V1
    # The current user's account: what deleting it would mean, and deleting it.
    class AccountsController < BaseController
      include ApiJson
      before_action :require_login!

      def show
        deletion = AccountDeletion.new(current_user)
        render json: {
          deletion: {
            blocked: deletion.blocked?,
            last_instance_admin: deletion.last_instance_admin?,
            sole_admin_projects: deletion.sole_admin_projects.map { { slug: it.slug, name: it.name } },
            connected_repositories: deletion.connected_repositories.map(&:full_path)
          }
        }
      end

      def destroy
        deletion = AccountDeletion.new(current_user)
        return render_error(:account_deletion_blocked, :unprocessable_content) if deletion.blocked?

        user = deletion.call
        audit!("user.deleted", subject: user)
        reset_session
        head :no_content
      end
    end
  end
end
