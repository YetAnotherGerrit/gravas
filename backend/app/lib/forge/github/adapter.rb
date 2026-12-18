module Forge
  module Github
    # github.com via a GitHub App. Users log in with the app's user-to-server
    # OAuth flow; those tokens expire after 8 hours and come with a refresh token.
    class Adapter < Forge::Base
      def authorize_url(redirect_uri:, state:, code_challenge: nil)
        query = { client_id: instance.client_id, redirect_uri:, state:, allow_signup: "true" }
        "#{instance.base_url}/login/oauth/authorize?#{query.to_query}"
      end

      def exchange_code(code:, redirect_uri:, code_verifier: nil)
        token_from request(:post, http(instance.base_url), "/login/oauth/access_token",
          client_id: instance.client_id, client_secret: instance.client_secret, code:, redirect_uri:)
      end

      def refresh_token(refresh_token)
        token_from request(:post, http(instance.base_url), "/login/oauth/access_token",
          client_id: instance.client_id, client_secret: instance.client_secret,
          grant_type: "refresh_token", refresh_token:)
      end

      def fetch_profile(access_token)
        user = request(:get, http(instance.api_url), "user", {},
          bearer(access_token).merge("Accept" => "application/vnd.github+json", "X-GitHub-Api-Version" => "2022-11-28"))
        Forge::Profile.new(
          uid: user.fetch("id").to_s,
          login: user.fetch("login"),
          name: user["name"].presence,
          avatar_url: user["avatar_url"],
          account_created_at: parse_time(user["created_at"])
        )
      end
    end
  end
end
