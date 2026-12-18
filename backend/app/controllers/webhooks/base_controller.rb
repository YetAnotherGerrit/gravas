module Webhooks
  # Forge webhooks: no session, no CSRF. Every delivery is authenticated
  # (HMAC signature or secret token) before any other work.
  class BaseController < ActionController::API
    private

    def payload
      @payload ||= JSON.parse(request.raw_post)
    rescue JSON::ParserError
      {}
    end

    def accepted(note = nil)
      render json: { ok: true, note: }.compact, status: :accepted
    end

    def unauthorized
      head :unauthorized
    end
  end
end
