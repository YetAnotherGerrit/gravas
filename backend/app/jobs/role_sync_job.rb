# Refreshes a user's forge permissions on the repositories of all projects
# (or only the given ones). Runs after login, when a repository is added, and
# every few hours for recently active users (SyncRecentRolesJob).
#
# A failed lookup keeps the previous permission. Changed permissions trigger
# a ranking recompute (role weights) of the affected projects' boards.
class RoleSyncJob < ApplicationJob
  queue_as :sync
  limits_concurrency to: 1, key: ->(user_id, *) { "role-sync-#{user_id}" }, duration: 15.minutes

  def perform(user_id, repository_ids = nil)
    user = User.find_by(id: user_id)
    return unless user

    changed = []
    user.identities.includes(:forge_instance).find_each do |identity|
      repositories_for(identity, repository_ids).each do |repository|
        role = identity.forge_instance.adapter.repository_role(repository, identity)
        changed << repository.id if store(repository, user, role)
      rescue Forge::RateLimited => e
        self.class.set(wait_until: e.reset_at + 5.seconds).perform_later(user_id, repository_ids)
        return
      rescue Forge::Error => e
        Rails.logger.warn("Role sync for user #{user.id} on #{repository.full_path} failed: #{e.message}")
      end
    end
    user.update_columns(roles_synced_at: Time.current) if repository_ids.nil?
    recompute(changed) if changed.any?
  end

  private

  def repositories_for(identity, repository_ids)
    scope = Repository.where(forge_instance_id: identity.forge_instance_id, id: ProjectRepository.select(:repository_id))
    scope = scope.where(id: repository_ids) if repository_ids
    scope.includes(:forge_instance, :connected_by)
  end

  # true when the role changed
  def store(repository, user, role)
    permission = RepositoryPermission.find_or_initialize_by(repository:, user:)
    changed = permission.role != role
    permission.update!(role:, synced_at: Time.current)
    changed
  end

  def recompute(repository_ids)
    projects = ProjectRepository.where(repository_id: repository_ids).select(:project_id)
    Board.request_recompute(Board.where(project_id: projects).pluck(:id))
  end
end
