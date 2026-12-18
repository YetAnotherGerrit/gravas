module Api
  module V1
    # Repositories the current user could add to a project (admin rights at
    # the forge), for the repository picker.
    class AvailableRepositoriesController < BaseController
      before_action :require_login!

      def index
        forge = ForgeInstance.enabled.find(params[:forge_instance_id])
        identity = current_user.identities.where(forge_instance: forge).order(last_login_at: :desc).first
        return render_error(:no_identity, :unprocessable_content) unless identity

        repos = forge.adapter.list_repositories(identity, query: params[:q].presence)
        render json: {
          repositories: repos.first(200).map(&:to_h),
          install_url: forge.github? ? forge.adapter.install_url : nil,
          can_manage_webhooks: forge.adapter.manages_webhooks?(identity)
        }
      rescue Forge::OAuthError
        render_error :reauth_required, :unprocessable_content
      rescue Forge::Error => e
        render_error :forge_error, :bad_gateway, detail: e.message
      end
    end
  end
end
