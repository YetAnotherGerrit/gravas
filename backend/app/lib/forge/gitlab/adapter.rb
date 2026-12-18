module Forge
  module Gitlab
    # gitlab.com or a self-hosted GitLab, via an OAuth application registered by
    # the instance admin. Access tokens expire after 2 hours; uses PKCE.
    class Adapter < Forge::Base
      def authorize_url(redirect_uri:, state:, code_challenge: nil)
        query = {
          client_id: instance.client_id, redirect_uri:, response_type: "code", state:,
          scope: instance.scopes.presence || ForgeInstance::GITLAB_DEFAULT_SCOPES
        }
        query.merge!(code_challenge:, code_challenge_method: "S256") if code_challenge
        "#{instance.base_url}/oauth/authorize?#{query.to_query}"
      end

      def exchange_code(code:, redirect_uri:, code_verifier: nil)
        params = { client_id: instance.client_id, client_secret: instance.client_secret,
                   grant_type: "authorization_code", code:, redirect_uri: }
        params[:code_verifier] = code_verifier if code_verifier
        token_from request(:post, http(instance.base_url), "/oauth/token", params)
      end

      def refresh_token(refresh_token)
        token_from request(:post, http(instance.base_url), "/oauth/token",
          client_id: instance.client_id, client_secret: instance.client_secret,
          grant_type: "refresh_token", refresh_token:)
      end

      def fetch_profile(access_token)
        user = request(:get, http("#{instance.api_url}/"), "user", {}, bearer(access_token))
        Forge::Profile.new(
          uid: user.fetch("id").to_s,
          login: user.fetch("username"),
          name: user["name"].presence,
          avatar_url: user["avatar_url"],
          account_created_at: parse_time(user["created_at"])
        )
      end

      def pkce?
        true
      end
    end
  end
end
