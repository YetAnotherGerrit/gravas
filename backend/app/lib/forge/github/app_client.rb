module Forge
  module Github
    # Authenticates as the GitHub App (RS256 JWT) and hands out installation
    # access tokens, cached until shortly before they expire (1 h).
    class AppClient
      def initialize(instance)
        @instance = instance
      end

      def jwt
        now = Time.now.to_i
        key = OpenSSL::PKey::RSA.new(@instance.private_key)
        JWT.encode({ iat: now - 60, exp: now + 540, iss: @instance.app_id.to_s }, key, "RS256")
      rescue OpenSSL::PKey::PKeyError => e
        raise Forge::Error, "GitHub App private key is invalid: #{e.message}"
      end

      def installation_token(installation_id)
        Rails.cache.fetch(cache_key(installation_id), expires_in: 50.minutes) do
          response = connection.post("app/installations/#{installation_id.to_i}/access_tokens")
          raise Forge::NotAccessible.new("GitHub App installation #{installation_id} not accessible (#{response.status})", status: response.status) unless response.status == 201
          response.body.fetch("token")
        end
      rescue Faraday::Error => e
        raise Forge::RequestError, "github unreachable: #{e.message}"
      end

      def forget_installation_token(installation_id)
        Rails.cache.delete(cache_key(installation_id))
      end

      # Installation id of the app on a repository, or nil if not installed.
      def installation_for(full_path)
        response = connection.get("repos/#{full_path}/installation")
        return response.body["id"] if response.status == 200
        return nil if response.status == 404

        raise Forge::RequestError.new("GitHub answered #{response.status} for the app installation of #{full_path}", status: response.status)
      rescue Faraday::Error => e
        raise Forge::RequestError, "github unreachable: #{e.message}"
      end

      private

      def cache_key(installation_id)
        "gravas/github/#{@instance.id}/installation-token/#{installation_id}"
      end

      def connection
        Faraday.new(url: @instance.api_url, headers: {
          "User-Agent" => "Gravas", "Accept" => "application/vnd.github+json",
          "X-GitHub-Api-Version" => "2022-11-28", "Authorization" => "Bearer #{jwt}"
        }) do |f|
          f.response :json, content_type: /\bjson$/
          f.options.open_timeout = 5
          f.options.timeout = 15
        end
      end
    end
  end
end
