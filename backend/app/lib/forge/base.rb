module Forge
  # Adapter interface. Later milestones add issue sync, roles and write-back.
  class Base
    attr_reader :instance

    def initialize(instance)
      @instance = instance
    end

    # URL to send the browser to for login. `code_challenge` is a PKCE S256
    # challenge for forges that support it (see #pkce?).
    def authorize_url(redirect_uri:, state:, code_challenge: nil)
      raise NotImplementedError
    end

    # Exchanges the callback code for a Forge::Token.
    def exchange_code(code:, redirect_uri:, code_verifier: nil)
      raise NotImplementedError
    end

    # Exchanges a refresh token for a new Forge::Token.
    def refresh_token(refresh_token)
      raise NotImplementedError
    end

    # The logged-in account as a Forge::Profile.
    def fetch_profile(access_token)
      raise NotImplementedError
    end

    def pkce?
      false
    end

    private

    def http(base_url)
      Faraday.new(url: base_url, headers: { "User-Agent" => "Gravas", "Accept" => "application/json" }) do |f|
        f.request :url_encoded
        f.response :json, content_type: /\bjson$/
        f.options.open_timeout = 5
        f.options.timeout = 15
      end
    end

    def request(method, conn, path, params = {}, headers = {})
      response = conn.public_send(method, path, params, headers)
      return response.body if response.success? && response.body.is_a?(Hash)

      if response.body.is_a?(Hash) && response.body["error"]
        raise OAuthError.new(response.body["error_description"] || response.body["error"], code: response.body["error"])
      end
      raise RequestError, "#{instance.host} answered #{response.status} for #{path}"
    rescue Faraday::Error => e
      raise RequestError, "#{instance.host} unreachable: #{e.message}"
    end

    def token_from(body)
      raise OAuthError.new(body["error_description"] || body["error"], code: body["error"]) if body["error"]
      raise OAuthError, "no access token in response" if body["access_token"].blank?

      now = Time.current
      Token.new(
        access_token: body["access_token"],
        refresh_token: body["refresh_token"].presence,
        expires_at: body["expires_in"].present? ? now + body["expires_in"].to_i : nil,
        refresh_token_expires_at: body["refresh_token_expires_in"].present? ? now + body["refresh_token_expires_in"].to_i : nil
      )
    end

    def bearer(token)
      { "Authorization" => "Bearer #{token}" }
    end

    def parse_time(value)
      Time.zone.parse(value.to_s) if value.present?
    end
  end
end
