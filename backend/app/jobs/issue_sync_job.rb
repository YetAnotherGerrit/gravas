# Pulls issues of one repository from its forge into the cache.
#   incremental: issues updated since the last sync (minus a safety overlap)
#   full:        all issues; cached issues the forge no longer lists are marked
#                deleted (deleted or transferred issues, lost label renames)
class IssueSyncJob < ApplicationJob
  queue_as :sync
  limits_concurrency to: 1, key: ->(repository_id, **) { "repository-#{repository_id}" }, duration: 15.minutes

  OVERLAP = 2.minutes

  def perform(repository_id, full: false)
    repository = Repository.find_by(id: repository_id)
    return unless repository&.forge_instance&.enabled?

    since = full ? nil : repository.synced_until&.-(OVERLAP)
    page = repository.adapter.list_issues(repository, since:, etag: full ? nil : repository.sync_etag)
    changed = 0
    unless page.not_modified
      upserter = IssueUpserter.new(repository)
      changed = upserter.upsert(page.issues)
      changed += upserter.mark_missing_as_deleted(page.issues.reject(&:skip).map(&:forge_issue_id)) if full
    end

    newest = page.issues.filter_map { Time.zone.parse(it.updated_at.to_s) if it.updated_at }.max
    repository.update!(
      synced_until: [ repository.synced_until, newest ].compact.max,
      sync_etag: page.not_modified ? repository.sync_etag : (full ? nil : page.etag),
      last_synced_at: Time.current,
      last_full_sync_at: full ? Time.current : repository.last_full_sync_at,
      sync_status: "ok", sync_error: nil
    )
    MaterializeBoardJob.enqueue_for(repository) if changed.positive? || full
  rescue Forge::RateLimited => e
    repository&.update_columns(sync_error: e.message)
    self.class.set(wait_until: e.reset_at + 5.seconds).perform_later(repository_id, full:)
  rescue Forge::Error => e
    repository&.update_columns(sync_status: "error", sync_error: e.message.first(1000), last_synced_at: Time.current)
    Rails.logger.warn("Issue sync of repository #{repository_id} failed: #{e.class}: #{e.message}")
  end
end
