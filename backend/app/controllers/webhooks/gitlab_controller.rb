module Webhooks
  # POST /webhooks/gitlab/:forge_instance_id, one project hook per repository
  # with its own secret token (X-Gitlab-Token).
  class GitlabController < BaseController
    before_action :verify_token!

    def create
      case payload["object_kind"]
      when "issue", "confidential_issue"
        IssueWebhookJob.perform_later(repository.id, number: payload.dig("object_attributes", "iid"))
        accepted
      else
        accepted("ignored")
      end
    end

    private

    def repository
      @repository ||= begin
        forge = ForgeInstance.where(kind: "gitlab").enabled.find_by(id: params[:forge_instance_id])
        forge&.issue_repositories&.find_by(forge_repo_id: payload.dig("project", "id").to_s)
      end
    end

    def verify_token!
      token = request.headers["X-Gitlab-Token"].to_s
      secret = repository&.webhook_secret
      return unauthorized if secret.blank? || token.blank?
      unauthorized unless ActiveSupport::SecurityUtils.secure_compare(secret, token)
    end
  end
end
