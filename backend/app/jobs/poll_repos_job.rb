# Recurring (config/recurring.yml): the fallback for missed or impossible
# webhooks (firewalled instances, GitLab without webhook). Also runs a daily
# full sync per repository to notice deleted and transferred issues.
class PollReposJob < ApplicationJob
  queue_as :sync

  def self.interval
    ENV.fetch("GRAVAS_POLL_INTERVAL_MINUTES", "10").to_i.clamp(1, 1440).minutes
  end

  FULL_SYNC_EVERY = 24.hours

  def perform
    due = Repository.joins(:forge_instance).where(forge_instances: { enabled: true })
      .where(id: ProjectRepository.select(:repository_id))
      .where("repositories.last_synced_at IS NULL OR repositories.last_synced_at < ?", self.class.interval.ago + 30.seconds)
    due.find_each do |repository|
      full = repository.last_full_sync_at.nil? || repository.last_full_sync_at < FULL_SYNC_EVERY.ago
      IssueSyncJob.perform_later(repository.id, full:)
    end
  end
end
