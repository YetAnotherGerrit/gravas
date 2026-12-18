# Applies one issue change announced by a webhook.
#   issue:  the issue as sent by GitHub (complete, used as is)
#   number: GitLab sends a partial payload, so the issue is fetched
class IssueWebhookJob < ApplicationJob
  queue_as :webhooks

  def perform(repository_id, issue: nil, number: nil, deleted_forge_issue_id: nil)
    repository = Repository.find_by(id: repository_id)
    return unless repository

    upserter = IssueUpserter.new(repository)
    changed =
      if deleted_forge_issue_id
        upserter.mark_deleted(deleted_forge_issue_id)
      elsif issue
        upserter.upsert([ Forge::Github::Mapper.issue(issue) ])
      else
        upserter.upsert([ repository.adapter.fetch_issue(repository, number) ])
      end
    MaterializeBoardJob.enqueue_for(repository) if changed.positive?
  rescue Forge::Error => e
    Rails.logger.warn("Webhook issue update for repository #{repository_id} failed: #{e.message}")
    IssueSyncJob.perform_later(repository_id)
  end
end
