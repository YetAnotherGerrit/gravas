# Recurring: refresh forge permissions of users active in the last 30 days.
class SyncRecentRolesJob < ApplicationJob
  queue_as :sync

  def perform
    User.active.where(last_login_at: 30.days.ago..).find_each { RoleSyncJob.perform_later(it.id) }
  end
end
