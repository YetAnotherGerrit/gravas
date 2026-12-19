# Deletes a user's account: personal data goes, votes stay. The user row is
# kept as an anonymous placeholder holding the votes (and their weights), and
# each forge identity is replaced by an IdentityTombstone. Blocked while the
# user is the only admin of a project or the last instance admin.
class AccountDeletion
  def initialize(user)
    @user = user
  end

  # Projects only this user administers.
  def sole_admin_projects
    Project.where(id: ProjectMembership.admins.where(user_id: @user.id).select(:project_id)).select do |project|
      project.memberships.admins.where.not(user_id: @user.id).joins(:user).merge(User.active).none?
    end
  end

  def last_instance_admin?
    @user.instance_admin? && User.active.instance_admins.where.not(id: @user.id).none?
  end

  # Repositories connected with one of the user's forge accounts (GitLab):
  # they stop syncing until an admin connects them again.
  def connected_repositories
    Repository.where(connected_by_id: @user.identities.select(:id)).order(:full_path)
  end

  def blocked? = last_instance_admin? || sole_admin_projects.any?

  def call
    raise ArgumentError, "account deletion is blocked" if blocked?

    expires_at = retention_days&.days&.from_now
    ApplicationRecord.transaction do
      @user.identities.includes(:forge_instance).find_each do |identity|
        IdentityTombstone.create!(uid_hmac: IdentityTombstone.hmac_for(identity.forge_instance, identity.forge_uid),
          user: @user, expires_at:, created_at: Time.current)
      end
      @user.identities.destroy_all # tokens included; GitLab repositories lose their connection
      @user.update!(name: nil, avatar_url: nil, instance_admin: false, last_login_at: nil, anonymized_at: Time.current)
      Skip.where(voter_id: @user.id).delete_all
      # The audit log keeps what happened, not who it was.
      AuditEvent.where(actor_id: @user.id).or(AuditEvent.where(subject_type: "User", subject_id: @user.id))
        .update_all([ "ip = NULL, data = data - 'login' - 'name'" ])
      ProjectMembership.where(user_id: @user.id).delete_all
    end
    @user
  end

  private

  def retention_days
    days = ENV["GRAVAS_TOMBSTONE_RETENTION_DAYS"].to_s.strip
    days.match?(/\A\d+\z/) && days.to_i.positive? ? days.to_i : nil
  end
end
