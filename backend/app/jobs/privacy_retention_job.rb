# Daily: forgets what is only kept for a while.
# - Identity tombstones past GRAVAS_TOMBSTONE_RETENTION_DAYS (default: kept);
#   the anonymous votes stay but can no longer be linked to anyone.
# - IP addresses in the audit log after GRAVAS_AUDIT_IP_RETENTION_DAYS
#   (default 90); the entries themselves stay.
class PrivacyRetentionJob < ApplicationJob
  queue_as :default

  def self.audit_ip_retention
    days = ENV.fetch("GRAVAS_AUDIT_IP_RETENTION_DAYS", "90").to_s.strip
    days.match?(/\A\d+\z/) && days.to_i.positive? ? days.to_i.days : nil
  end

  def perform
    IdentityTombstone.where(expires_at: ...Time.current).delete_all
    if (retention = self.class.audit_ip_retention)
      AuditEvent.where.not(ip: nil).where(created_at: ...retention.ago).update_all(ip: nil)
    end
  end
end
