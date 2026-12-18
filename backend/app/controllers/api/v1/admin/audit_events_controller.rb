module Api
  module V1
    module Admin
      class AuditEventsController < BaseController
        LIMIT = 100

        def index
          events = AuditEvent.includes(:actor).order(id: :desc).limit(LIMIT)
          events = events.where("id < ?", params[:before].to_i) if params[:before].present?
          render json: {
            audit_events: events.map do |e|
              { id: e.id, action: e.action, created_at: e.created_at, ip: e.ip, data: e.data,
                actor: e.actor && { id: e.actor.id, name: e.actor.display_name },
                subject_type: e.subject_type, subject_id: e.subject_id }
            end
          }
        end
      end
    end
  end
end
