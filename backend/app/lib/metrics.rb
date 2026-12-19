require "prometheus/client/formats/text"

# Prometheus metrics for GET /metrics (see MetricsController): this process's
# request metrics (RequestMetrics) plus instance-wide figures read from the
# database at scrape time (the same on every replica).
module Metrics
  def self.text
    Prometheus::Client::Formats::Text.marshal(RequestMetrics::REGISTRY) + Prometheus::Client::Formats::Text.marshal(instance_registry)
  end

  # Figures from the database, gathered fresh for each scrape.
  def self.instance_registry
    registry = Prometheus::Client::Registry.new
    gauge = ->(name, doc, value) { registry.gauge(name, docstring: doc).set(value.to_f) }
    lag = Board.where.not(recompute_requested_at: nil).minimum(:recompute_requested_at)

    gauge.call(:gravas_users, "Active users", User.active.count)
    gauge.call(:gravas_projects, "Projects", Project.count)
    gauge.call(:gravas_boards, "Boards", Board.count)
    gauge.call(:gravas_votes, "Counted votes", Vote.active.count)
    gauge.call(:gravas_votes_last_hour, "Votes cast in the last hour", Vote.where(created_at: 1.hour.ago..).count)
    gauge.call(:gravas_voters_last_day, "People who voted in the last 24 hours",
      Vote.where(created_at: 1.day.ago..).distinct.count(:voter_id))
    gauge.call(:gravas_recompute_lag_seconds, "Age of the oldest pending ranking recompute", lag ? Time.current - lag : 0)
    gauge.call(:gravas_repositories_sync_errors, "Repositories whose last sync failed", Repository.where(sync_status: "error").count)
    gauge.call(:gravas_writeback_errors, "Boards whose last write-back had problems", Board.where.not(writeback_error: nil).count)
    gauge.call(:gravas_jobs_ready, "Jobs waiting to run", SolidQueue::ReadyExecution.count)
    gauge.call(:gravas_jobs_scheduled, "Jobs scheduled for later", SolidQueue::ScheduledExecution.count)
    gauge.call(:gravas_jobs_failed, "Failed jobs", SolidQueue::FailedExecution.count)
    registry
  end
end
