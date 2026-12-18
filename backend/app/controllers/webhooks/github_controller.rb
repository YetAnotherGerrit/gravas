module Webhooks
  # POST /webhooks/github (URL from the GitHub App manifest)
  class GithubController < BaseController
    before_action :verify_signature!

    def create
      case request.headers["X-GitHub-Event"]
      when "ping" then accepted("pong")
      when "issues" then issues_event
      when "label" then label_event
      when "installation", "installation_repositories" then installation_event
      else accepted("ignored") # member/membership/organization: role sync (later)
      end
    end

    private

    def forge
      @forge ||= ForgeInstance.where(kind: "github").enabled.find_by(id: params[:forge_instance_id]) ||
        ForgeInstance.where(kind: "github").enabled.order(:id).first
    end

    def verify_signature!
      signature = request.headers["X-Hub-Signature-256"].to_s
      secret = forge&.webhook_secret
      return unauthorized if secret.blank? || !signature.start_with?("sha256=")

      expected = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, request.raw_post)}"
      unauthorized unless ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    end

    def repository
      @repository ||= forge.issue_repositories.find_by(forge_repo_id: payload.dig("repository", "id").to_s)
    end

    def issues_event
      return accepted("unknown repository") unless repository

      issue = payload.fetch("issue", {})
      if %w[deleted transferred].include?(payload["action"])
        IssueWebhookJob.perform_later(repository.id, deleted_forge_issue_id: issue["id"].to_s)
      else
        IssueWebhookJob.perform_later(repository.id, issue:)
      end
      accepted
    end

    # Renamed or deleted labels change issues without issue events.
    def label_event
      return accepted("unknown repository") unless repository
      IssueSyncJob.perform_later(repository.id, full: true) if %w[edited deleted].include?(payload["action"])
      accepted
    end

    def installation_event
      installation_id = payload.dig("installation", "id")
      repos = Array(payload["repositories"]) + Array(payload["repositories_added"])
      removed = Array(payload["repositories_removed"])
      Forge::Github::AppClient.new(forge).forget_installation_token(installation_id) if installation_id

      if %w[deleted suspend].include?(payload["action"])
        forge.issue_repositories.where(installation_id:).update_all(installation_id: nil, sync_status: "error",
          sync_error: "The GitHub App was uninstalled or suspended.")
      else
        forge.issue_repositories.where(forge_repo_id: removed.map { it["id"].to_s })
          .update_all(installation_id: nil, sync_status: "error", sync_error: "The GitHub App lost access to this repository.")
        forge.issue_repositories.where(forge_repo_id: repos.map { it["id"].to_s }).find_each do |repo|
          repo.update!(installation_id:, sync_error: nil)
          IssueSyncJob.perform_later(repo.id, full: true)
        end
      end
      accepted
    end
  end
end
