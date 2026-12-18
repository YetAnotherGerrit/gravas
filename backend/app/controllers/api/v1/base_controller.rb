module Api
  module V1
    class BaseController < ApplicationController
      rescue_from ActiveRecord::RecordNotFound, with: :render_not_found
      rescue_from ActionController::InvalidAuthenticityToken do
        render_error :invalid_csrf_token, :unprocessable_content
      end
      rescue_from ActionController::ParameterMissing do |e|
        render_error :bad_request, :bad_request, detail: e.message
      end

      def not_found
        render_not_found
      end

      private

      def require_login!
        render_error :unauthenticated, :unauthorized unless current_user
      end

      def require_instance_admin!
        return render_error(:unauthenticated, :unauthorized) unless current_user
        render_error :forbidden, :forbidden unless current_user.instance_admin?
      end

      def render_not_found
        render_error :not_found, :not_found
      end

      def render_error(code, status, detail: nil, **extra)
        error = { code: code.to_s, message: I18n.t("gravas.errors.#{code}", default: code.to_s.humanize) }
        error[:detail] = detail if detail
        render json: { error: error.merge(extra) }, status:
      end

      def render_validation_errors(record)
        render_error :validation_failed, :unprocessable_content,
          fields: record.errors.to_hash(true), detail: record.errors.full_messages.to_sentence
      end

      def audit!(action, subject: nil, **data)
        AuditEvent.record!(action, actor: current_user, subject:, ip: request.remote_ip, **data)
      end
    end
  end
end
