module Api
  module V1
    # The SPA's bootstrap call: who is logged in, the CSRF token for writes, the
    # forges to offer on the login page and whether first-run setup is pending.
    class SessionsController < BaseController
      include ApiJson

      def show
        render json: {
          user: current_user && user_json(current_user),
          csrf_token: form_authenticity_token,
          forges: ForgeInstance.enabled.order(:id).map { forge_json(it) },
          setup: Setup.state.merge(authorized: setup_authorized?)
        }
      end

      def destroy
        audit!("user.logout", subject: current_user) if current_user
        reset_session
        head :no_content
      end
    end
  end
end
