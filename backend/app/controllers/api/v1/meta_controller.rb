module Api
  module V1
    # Instance information for the SPA shell; also a readiness probe that touches the database.
    class MetaController < BaseController
      def show
        database = database_ok?
        render json: {
          name: "Gravas",
          version: Rails.configuration.x.version,
          source_url: Rails.configuration.x.source_url,
          locale: I18n.locale,
          available_locales: I18n.available_locales,
          database: database ? "ok" : "unavailable"
        }, status: database ? :ok : :service_unavailable
      end

      private

      def database_ok?
        ActiveRecord::Base.connection.select_value("SELECT 1") == 1
      rescue ActiveRecord::ActiveRecordError, PG::Error
        false
      end
    end
  end
end
