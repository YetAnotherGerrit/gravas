module Forge
  module Gitlab
    # gitlab.com or a self-hosted GitLab, via an OAuth application registered by
    # the instance admin (PKCE, 2 h tokens). GitLab has no app installations, so
    # a repository is read with the token of the project admin who connected it.
    class Adapter < Forge::Base
      MAINTAINER = 40

      # --- Login ---------------------------------------------------------------

      def authorize_url(redirect_uri:, state:, code_challenge: nil, extra_scopes: [])
        scopes = (instance.scopes.presence || ForgeInstance::GITLAB_DEFAULT_SCOPES).split | extra_scopes
        query = { client_id: instance.client_id, redirect_uri:, response_type: "code", state:, scope: scopes.join(" ") }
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
        user = request(:get, api(access_token), "user")
        Forge::Profile.new(
          uid: user.fetch("id").to_s, login: user.fetch("username"), name: user["name"].presence,
          avatar_url: user["avatar_url"], account_created_at: parse_time(user["created_at"])
        )
      end

      def pkce? = true

      # --- Repositories ------------------------------------------------------

      # Projects where the user is at least Maintainer (can manage webhooks).
      def list_repositories(identity, query: nil)
        params = { membership: true, min_access_level: MAINTAINER, per_page: 100, order_by: "path", sort: "asc", simple: false }
        params[:search] = query if query.present?
        request(:get, api(identity.fresh_access_token!), "projects", params).map { repo_info(it) }
      end

      def fetch_repository(identity, full_path)
        repo_info(request(:get, api(identity.fresh_access_token!), "projects/#{ERB::Util.url_encode(full_path)}"))
      end

      def prepare_repository(repository)
        raise Forge::NotAccessible, "#{repository.full_path} needs a connected GitLab account" unless repository.connected_by
      end

      # --- Issues ------------------------------------------------------------

      def list_issues(repository, since: nil, etag: nil)
        params = { scope: "all", order_by: "updated_at", sort: "asc", per_page: 100, with_labels_details: true }
        params[:updated_after] = since.utc.iso8601 if since
        issues = []
        each_page(repo_api(repository), "projects/#{repository.forge_repo_id}/issues", params, {}) do |response|
          issues.concat(response.body.map { Mapper.issue(it) })
        end
        Forge::IssuePage.new(issues:, etag: nil, not_modified: false)
      end

      def fetch_issue(repository, number)
        Mapper.issue(request(:get, repo_api(repository), "projects/#{repository.forge_repo_id}/issues/#{number.to_i}",
          with_labels_details: true))
      end

      # --- Write-back ----------------------------------------------------------

      # Labels only (GitLab custom fields are a paid feature); writing needs
      # the `api` scope of the account that connected the repository.
      def writeback_support(repository)
        return { labels: true, fields: false, reason: nil } if manages_webhooks?(repository.connected_by)

        { labels: false, fields: false, reason: "api_scope_required" }
      end

      def ensure_label(repository, name, color)
        request(:post, repo_api(repository), "projects/#{repository.forge_repo_id}/labels",
          { name:, color: "##{color}" }.to_json, { "Content-Type" => "application/json" })
      rescue Forge::RequestError => e
        raise unless e.status == 409 # already exists
      end

      def add_issue_label(repository, number, name) = update_labels(repository, number, add_labels: name)
      def remove_issue_label(repository, number, name) = update_labels(repository, number, remove_labels: name)

      # --- Roles ---------------------------------------------------------------

      # GitLab access levels: 50 Owner, 40 Maintainer, 30 Developer,
      # 20 Reporter, 15 Planner, 10 Guest, 5 Minimal access.
      def repository_role(repository, identity)
        member = request(:get, repo_api(repository),
          "projects/#{repository.forge_repo_id}/members/all/#{identity.forge_uid.to_i}")
        case member["access_level"].to_i
        when 50.. then "admin"
        when 40...50 then "maintain"
        when 30...40 then "write"
        when 15...30 then "triage"
        when 10...15 then "read"
        else "none"
        end
      rescue Forge::NotAccessible => e
        raise unless e.status == 404

        "none"
      end

      # --- Webhooks ------------------------------------------------------------

      def manages_webhooks?(identity)
        identity&.scopes.to_s.split.include?("api")
      end

      def create_webhook(repository, url:, secret:)
        hook = request(:post, repo_api(repository), "projects/#{repository.forge_repo_id}/hooks",
          { url:, token: secret, issues_events: true, confidential_issues_events: false,
            push_events: false, enable_ssl_verification: true }.to_json, { "Content-Type" => "application/json" })
        hook.fetch("id").to_s
      end

      def delete_webhook(repository)
        return unless repository.webhook_id
        call(:delete, repo_api(repository), "projects/#{repository.forge_repo_id}/hooks/#{repository.webhook_id}")
      rescue Forge::NotAccessible
        nil # already gone
      end

      private

      def api(token)
        http("#{instance.api_url}/", bearer(token))
      end

      def repo_api(repository)
        identity = repository.connected_by
        raise Forge::NotAccessible, "#{repository.full_path} has no connected GitLab account" unless identity
        api(identity.fresh_access_token!)
      end

      def update_labels(repository, number, change)
        request(:put, repo_api(repository), "projects/#{repository.forge_repo_id}/issues/#{number.to_i}",
          change.to_json, { "Content-Type" => "application/json" })
      end

      def repo_info(project)
        access = [ project.dig("permissions", "project_access", "access_level"),
                   project.dig("permissions", "group_access", "access_level") ].compact.max.to_i
        Forge::RepoInfo.new(
          forge_repo_id: project.fetch("id").to_s, full_path: project.fetch("path_with_namespace"),
          html_url: project.fetch("web_url"), private: project["visibility"] != "public",
          admin: access >= MAINTAINER, description: project["description"]
        )
      end
    end
  end
end
