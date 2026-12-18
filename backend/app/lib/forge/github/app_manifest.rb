module Forge
  module Github
    # GitHub App manifest flow: the setup wizard posts a manifest to GitHub, the
    # admin confirms there, and GitHub redirects back with a code that converts
    # into the new app's credentials. https://docs.github.com/apps/sharing-github-apps/registering-a-github-app-from-a-manifest
    class AppManifest
      GITHUB_URL = "https://github.com".freeze
      API_URL = "https://api.github.com".freeze
      NAME_MAX = 34

      def initialize(base_url:, name: nil, public: true, organization: nil)
        @base_url = base_url
        @name = name.presence || default_name
        @public = public
        @organization = organization.presence
      end

      # Where the browser has to POST the manifest (form field "manifest").
      def action_url(state:)
        path = @organization ? "/organizations/#{ERB::Util.url_encode(@organization)}/settings/apps/new" : "/settings/apps/new"
        "#{GITHUB_URL}#{path}?#{{ state: }.to_query}"
      end

      # Webhooks need a URL GitHub can reach; skipped for localhost setups.
      def webhooks?
        host = URI(@base_url).host
        !(host == "localhost" || host.end_with?(".localhost") || host.start_with?("127.") || host == "::1")
      end

      def to_h
        manifest = {
          name: @name.first(NAME_MAX),
          url: @base_url,
          description: "Gravas: pairwise issue ranking for #{URI(@base_url).host}",
          redirect_url: "#{@base_url}/auth/setup/github/callback",
          callback_urls: [ "#{@base_url}/auth/callback" ],
          public: @public,
          request_oauth_on_install: false,
          default_permissions: {
            metadata: "read",
            issues: "write",               # read issues; labels + comment write-back
            members: "read",               # org/team roles for vote weights
            organization_projects: "write" # Projects v2 priority field write-back
          }
        }
        if webhooks?
          manifest[:hook_attributes] = { url: "#{@base_url}/webhooks/github", active: true }
          manifest[:default_events] = %w[issues label member membership organization]
        end
        manifest
      end

      def to_json(*) = to_h.to_json

      # Exchanges the redirect code for the app's credentials.
      def self.convert(code)
        conn = Faraday.new(url: API_URL, headers: { "User-Agent" => "Gravas", "Accept" => "application/vnd.github+json" }) do |f|
          f.response :json, content_type: /\bjson$/
          f.options.open_timeout = 5
          f.options.timeout = 15
        end
        response = conn.post("app-manifests/#{ERB::Util.url_encode(code)}/conversions")
        raise Forge::OAuthError, "GitHub rejected the app manifest code (#{response.status})" unless response.status == 201

        response.body
      rescue Faraday::Error => e
        raise Forge::RequestError, "github.com unreachable: #{e.message}"
      end

      private

      def default_name
        "Gravas #{URI(@base_url).host}"
      end
    end
  end
end
