module Api
  module V1
    module Admin
      # Forge configuration. During first-run setup the unlocked wizard may also
      # create forges (there is no admin yet who could).
      class ForgeInstancesController < BaseController
        skip_before_action :require_instance_admin!, only: :create
        before_action :require_admin_or_setup!, only: :create

        PERMITTED = %i[kind name base_url api_url enabled client_id client_secret scopes app_id app_slug private_key webhook_secret].freeze

        def index
          render json: { forge_instances: ForgeInstance.includes(:identities).order(:id).map { forge_admin_json(it) },
                         callback_url: oauth_callback_url }
        end

        def create
          forge = ForgeInstance.new(forge_params)
          if forge.save
            audit!("forge.created", subject: forge, host: forge.host, kind: forge.kind)
            render json: { forge_instance: forge_admin_json(forge) }, status: :created
          else
            render_validation_errors(forge)
          end
        end

        def update
          forge = ForgeInstance.find(params[:id])
          attrs = forge_params.except(:kind)
          # Secrets are write-only: blank means "keep the stored value".
          %i[client_secret private_key webhook_secret].each { |k| attrs.delete(k) if attrs[k].blank? }
          if forge.update(attrs)
            audit!("forge.updated", subject: forge, host: forge.host, changed: forge.saved_changes.keys - %w[updated_at])
            render json: { forge_instance: forge_admin_json(forge) }
          else
            render_validation_errors(forge)
          end
        end

        def destroy
          forge = ForgeInstance.find(params[:id])
          if forge.destroy
            audit!("forge.deleted", host: forge.host, kind: forge.kind)
            head :no_content
          else
            render_error :forge_in_use, :unprocessable_content, detail: forge.errors.full_messages.to_sentence
          end
        end

        private

        def forge_params
          params.require(:forge_instance).permit(*PERMITTED)
        end

        def require_admin_or_setup!
          return if current_user&.instance_admin? || setup_authorized?
          current_user ? render_error(:forbidden, :forbidden) : render_error(:unauthenticated, :unauthorized)
        end
      end
    end
  end
end
