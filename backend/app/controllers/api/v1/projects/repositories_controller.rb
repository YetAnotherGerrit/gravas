module Api
  module V1
    module Projects
      class RepositoriesController < BaseController
        include ApiJson
        include ProjectScoped
        before_action :require_login!
        before_action :set_project
        before_action :require_project_admin!, except: :index
        before_action :set_repository, only: %i[destroy sync webhook]

        def index
          repositories = @project.repositories.includes(:forge_instance).order(:full_path)
          render json: { repositories: repositories.map { repository_json(it, project: @project) } }
        end

        def create
          forge = ForgeInstance.enabled.find(params.require(:forge_instance_id))
          repository = RepositoryConnector.new(
            project: @project, user: current_user, forge_instance: forge,
            full_path: params.require(:full_path), base_url: request.base_url
          ).call
          audit!("project.repository_added", subject: @project, repository: repository.full_path, forge: forge.host)
          render json: { repository: repository_json(repository, project: @project) }, status: :created
        rescue RepositoryConnector::Error => e
          render_error e.code, :unprocessable_content, detail: e.message
        rescue Forge::Error => e
          render_error :forge_error, :bad_gateway, detail: e.message
        end

        def destroy
          @project.project_repositories.find_by!(repository: @repository).destroy!
          cleanup_unused(@repository)
          @project.boards.each { MaterializeBoardJob.perform_later(it.id) }
          audit!("project.repository_removed", subject: @project, repository: @repository.full_path)
          head :no_content
        end

        def sync
          IssueSyncJob.perform_later(@repository.id, full: true)
          head :accepted
        end

        # GitLab: create the project hook now (after the admin granted `api`).
        def webhook
          return render_error(:not_supported, :unprocessable_content) unless @repository.forge_instance.gitlab?

          identity = current_user.identities.find_by(forge_instance: @repository.forge_instance)
          adapter = @repository.adapter
          return render_error(:api_scope_required, :unprocessable_content) unless adapter.manages_webhooks?(identity)

          @repository.update!(connected_by: identity, webhook_secret: @repository.webhook_secret.presence || SecureRandom.hex(32))
          adapter.delete_webhook(@repository)
          @repository.update!(webhook_id: adapter.create_webhook(@repository, url: @repository.webhook_url(request.base_url),
            secret: @repository.webhook_secret))
          render json: { repository: repository_json(@repository, project: @project) }
        rescue Forge::Error => e
          render_error :forge_error, :bad_gateway, detail: e.message
        end

        private

        def set_repository
          @repository = @project.repositories.find(params[:id])
        end

        # A repository no project uses any more: drop its webhook and cache.
        def cleanup_unused(repository)
          return if repository.project_repositories.exists?
          repository.adapter.delete_webhook(repository) if repository.forge_instance.gitlab?
          repository.destroy!
        rescue Forge::Error, ActiveRecord::ActiveRecordError => e
          Rails.logger.warn("Cleanup of repository #{repository.id} failed: #{e.message}")
        end
      end
    end
  end
end
