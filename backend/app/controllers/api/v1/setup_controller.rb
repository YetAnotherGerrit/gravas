module Api
  module V1
    # First-run setup wizard. Unlocked with the setup code; afterwards instance
    # admins can use the same endpoints to (re)configure forges.
    class SetupController < BaseController
      include ApiJson
      before_action :require_setup_access!, except: %i[show unlock]

      def show
        render json: Setup.state.merge(
          authorized: setup_authorized? || current_user&.instance_admin? || false,
          callback_url: oauth_callback_url,
          forges: ForgeInstance.order(:id).map { forge_json(it).merge(enabled: it.enabled) }
        )
      end

      def unlock
        return render_error(:setup_complete, :conflict) unless Setup.required?

        if Setup.valid_code?(params.require(:code))
          session[:setup_authorized] = true
          AuditEvent.record!("setup.unlocked", ip: request.remote_ip)
          render json: Setup.state.merge(authorized: true)
        else
          AuditEvent.record!("setup.unlock_failed", ip: request.remote_ip)
          render_error :invalid_setup_code, :unprocessable_content
        end
      end

      # Builds the GitHub App manifest; the SPA posts it to GitHub in a form.
      def github_manifest
        manifest = Forge::Github::AppManifest.new(
          base_url: request.base_url,
          name: params[:name],
          public: ActiveModel::Type::Boolean.new.cast(params.fetch(:public, true)),
          organization: params[:organization]
        )
        state = SecureRandom.urlsafe_base64(24)
        session[:github_manifest_state] = state
        render json: { action_url: manifest.action_url(state:), manifest: manifest.to_json, webhooks: manifest.webhooks? }
      end

      private

      def require_setup_access!
        return if setup_authorized? || current_user&.instance_admin?
        render_error :forbidden, :forbidden
      end
    end
  end
end
