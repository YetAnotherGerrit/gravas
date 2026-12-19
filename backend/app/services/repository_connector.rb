# Adds a forge repository to a project. The user must have admin rights on the
# repository at the forge (GitHub admin, GitLab Maintainer or higher).
class RepositoryConnector
  class Error < StandardError
    attr_reader :code

    def initialize(code, message = code.to_s)
      super(message)
      @code = code
    end
  end

  def initialize(project:, user:, forge_instance:, full_path:, base_url:)
    @project = project
    @user = user
    @forge = forge_instance
    @full_path = full_path.to_s.strip.delete_prefix("/").delete_suffix("/")
    @base_url = base_url
  end

  def call
    identity = @user.identities.where(forge_instance: @forge).order(last_login_at: :desc).first
    raise Error, :no_identity unless identity

    info = @forge.adapter.fetch_repository(identity, @full_path)
    raise Error, :not_repo_admin unless info.admin

    repository = Repository.find_or_initialize_by(forge_instance: @forge, forge_repo_id: info.forge_repo_id)
    raise Error, :already_added if repository.persisted? && @project.repositories.include?(repository)

    repository.assign_attributes(full_path: info.full_path, html_url: info.html_url, private: info.private)
    repository.connected_by = identity if @forge.gitlab? && (repository.connected_by.nil? || repository.new_record?)
    begin
      @forge.adapter.prepare_repository(repository)
    rescue Forge::NotAccessible => e
      raise Error.new(:app_not_installed, e.message) if @forge.github?
      raise
    end

    Repository.transaction do
      repository.save!
      @project.project_repositories.create!(repository:, added_by: @user)
    end
    setup_gitlab_webhook(repository, identity) if @forge.gitlab?
    IssueSyncJob.perform_later(repository.id, full: true) if repository.last_synced_at.nil?
    sync_roles(repository)
    repository
  rescue Forge::NotAccessible
    raise Error, :repo_not_found
  end

  private

  # Permissions on the new repository for everyone likely to use it soon:
  # the admin adding it and recently active users of the same forge.
  def sync_roles(repository)
    user_ids = Identity.where(forge_instance: @forge).joins(:user)
      .where(users: { last_login_at: 30.days.ago.. }).distinct.pluck(:user_id) | [ @user.id ]
    user_ids.each { RoleSyncJob.perform_later(it, [ repository.id ]) }
  end

  def setup_gitlab_webhook(repository, identity)
    return if repository.webhook_id.present?

    repository.update!(webhook_secret: SecureRandom.hex(32)) if repository.webhook_secret.blank?
    return unless @forge.adapter.manages_webhooks?(identity)

    hook_id = @forge.adapter.create_webhook(repository, url: repository.webhook_url(@base_url), secret: repository.webhook_secret)
    repository.update!(webhook_id: hook_id)
  rescue Forge::Error => e
    Rails.logger.warn("Could not create GitLab webhook for #{repository.full_path}: #{e.message}")
  end
end
