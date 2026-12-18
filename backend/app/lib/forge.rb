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
  class RequestError < Error; end

  Profile = Data.define(:uid, :login, :name, :avatar_url, :account_created_at)
  Token = Data.define(:access_token, :refresh_token, :expires_at, :refresh_token_expires_at)

  ADAPTERS = { "github" => "Forge::Github::Adapter", "gitlab" => "Forge::Gitlab::Adapter" }.freeze

  def self.adapter_for(forge_instance)
    ADAPTERS.fetch(forge_instance.kind).constantize.new(forge_instance)
  end
end
