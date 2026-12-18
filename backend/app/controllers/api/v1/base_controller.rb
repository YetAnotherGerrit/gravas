module Api
  module V1
    class BaseController < ApplicationController
      rescue_from ActiveRecord::RecordNotFound, with: :render_not_found

      def not_found
        render_not_found
      end

      private

      def render_not_found
        render json: { error: { code: "not_found", message: I18n.t("gravas.errors.not_found") } }, status: :not_found
      end
    end
  end
end
