module Api
  module V1
    class IdentitiesController < BaseController
      include ApiJson
      before_action :require_login!

      # Unlinks a forge account. The last identity cannot be removed (account
      # deletion is a separate flow).
      def destroy
        identity = current_user.identities.find(params[:id])
        if current_user.identities.count <= 1
          return render_error(:last_identity, :unprocessable_content)
        end

        identity.destroy!
        audit!("identity.unlinked", subject: current_user, forge: identity.forge_instance.host, login: identity.login)
        render json: { user: user_json(current_user.reload) }
      end
    end
  end
end
