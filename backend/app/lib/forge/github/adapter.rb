module Forge
  module Github
    # github.com via a GitHub App. Users log in with the app's user-to-server
    # OAuth flow (8 h tokens with refresh). Issues are read with installation
    # tokens, so syncing does not depend on any user's token.
    class Adapter < Forge::Base
      API_HEADERS = { "Accept" => "application/vnd.github+json", "X-GitHub-Api-Version" => "2022-11-28" }.freeze

      # --- Login ---------------------------------------------------------------

      def authorize_url(redirect_uri:, state:, code_challenge: nil, extra_scopes: [])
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
        user = request(:get, api(access_token), "user")
        Forge::Profile.new(
          uid: user.fetch("id").to_s, login: user.fetch("login"), name: user["name"].presence,
          avatar_url: user["avatar_url"], account_created_at: parse_time(user["created_at"])
        )
      end

      # --- Repositories ------------------------------------------------------

      # Repositories in the app's installations that the user can access.
      def list_repositories(identity, query: nil)
        conn = api(identity.fresh_access_token!)
        repos = []
        installations = request(:get, conn, "user/installations", per_page: 100).fetch("installations", [])
        installations.each do |installation|
          each_page(conn, "user/installations/#{installation['id']}/repositories", { per_page: 100 }, {}) do |response|
            repos.concat(response.body.fetch("repositories", []).map { repo_info(it) })
          end
        end
        repos = repos.select { it.full_path.downcase.include?(query.downcase) } if query.present?
        repos.uniq(&:forge_repo_id).sort_by { it.full_path.downcase }
      end

      def fetch_repository(identity, full_path)
        repo_info(request(:get, api(identity.fresh_access_token!), "repos/#{full_path}"))
      end

      def prepare_repository(repository)
        installation_id = app_client.installation_for(repository.full_path)
        raise Forge::NotAccessible, "The GitHub App is not installed on #{repository.full_path}" unless installation_id
        repository.installation_id = installation_id
      end

      def install_url
        "#{instance.base_url}/apps/#{instance.app_slug}/installations/new" if instance.app_slug.present?
      end

      # --- Issues ------------------------------------------------------------

      def list_issues(repository, since: nil, etag: nil)
        conn = installation_api(repository)
        params = { state: "all", sort: "updated", direction: "asc", per_page: 100 }
        params[:since] = since.utc.iso8601 if since
        issues = []
        first_etag = nil
        first = true
        each_page(conn, "repositories/#{repository.forge_repo_id}/issues", params, etag ? { "If-None-Match" => etag } : {}) do |response|
          if first
            return Forge::IssuePage.new(issues: [], etag:, not_modified: true) if response.status == 304
            first_etag = response.headers["etag"]
            first = false
          end
          issues.concat(response.body.map { Mapper.issue(it) })
        end
        Forge::IssuePage.new(issues:, etag: first_etag, not_modified: false)
      end

      def fetch_issue(repository, number)
        Mapper.issue(request(:get, installation_api(repository), "repositories/#{repository.forge_repo_id}/issues/#{number.to_i}"))
      end

      # --- Roles ---------------------------------------------------------------

      GITHUB_ROLES = %w[read triage write maintain admin].freeze

      def repository_role(repository, identity)
        body = request(:get, installation_api(repository),
          "repositories/#{repository.forge_repo_id}/collaborators/#{ERB::Util.url_encode(identity.login)}/permission")
        role = body["role_name"].presence || body["permission"]
        GITHUB_ROLES.include?(role) ? role : "none"
      rescue Forge::NotAccessible => e
        raise unless e.status == 404

        "none"
      end

      private

      def api(token)
        http(instance.api_url, API_HEADERS.merge(bearer(token)))
      end

      def installation_api(repository)
        raise Forge::NotAccessible, "#{repository.full_path} has no GitHub App installation" unless repository.installation_id
        api(app_client.installation_token(repository.installation_id))
      end

      def app_client
        @app_client ||= AppClient.new(instance)
      end

      def repo_info(repo)
        Forge::RepoInfo.new(
          forge_repo_id: repo.fetch("id").to_s, full_path: repo.fetch("full_name"), html_url: repo.fetch("html_url"),
          private: repo["private"] == true, admin: repo.dig("permissions", "admin") == true,
          description: repo["description"]
        )
      end
    end
  end
end
