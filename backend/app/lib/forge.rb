# Forge adapters: one interface over GitHub and GitLab (Forgejo/Gitea can follow).
module Forge
  class Error < StandardError; end

  # The forge rejected an OAuth step (bad code, revoked app, ...). `code` is the
  # forge's error identifier when it sent one.
  class OAuthError < Error
    attr_reader :code

    def initialize(message, code: nil)
      super(message)
      @code = code
    end
  end

  # The forge could not be reached or answered with an unexpected status.
  class RequestError < Error
    attr_reader :status

    def initialize(message, status: nil)
      super(message)
      @status = status
    end
  end

  # API rate limit hit; retry after `reset_at`.
  class RateLimited < RequestError
    attr_reader :reset_at

    def initialize(message, reset_at:)
      super(message, status: 429)
      @reset_at = reset_at
    end
  end

  # The repository is gone or Gravas lost access (app uninstalled, token revoked).
  class NotAccessible < RequestError; end

  Profile = Data.define(:uid, :login, :name, :avatar_url, :account_created_at)
  Token = Data.define(:access_token, :refresh_token, :expires_at, :refresh_token_expires_at, :scopes) do
    def initialize(access_token:, refresh_token: nil, expires_at: nil, refresh_token_expires_at: nil, scopes: nil)
      super
    end
  end

  # A repository as the forge describes it; `admin` is the viewer's permission.
  RepoInfo = Data.define(:forge_repo_id, :full_path, :html_url, :private, :admin, :description) do
    def initialize(forge_repo_id:, full_path:, html_url:, private:, admin:, description: nil)
      super
    end
  end

  # An issue normalized across forges.
  IssueData = Data.define(
    :forge_issue_id, :number, :title, :body_md, :labels, :issue_type, :issue_type_color, :milestone, :state,
    :assignees, :author, :reactions, :html_url, :created_at, :updated_at, :closed_at, :skip
  )

  # Result of an incremental issue listing.
  IssuePage = Data.define(:issues, :etag, :not_modified)

  ADAPTERS = { "github" => "Forge::Github::Adapter", "gitlab" => "Forge::Gitlab::Adapter" }.freeze

  def self.adapter_for(forge_instance)
    ADAPTERS.fetch(forge_instance.kind).constantize.new(forge_instance)
  end
end
