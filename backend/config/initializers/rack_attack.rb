# Per-IP and per-user request limits (Traefik adds coarse per-IP limits in
# front). Counters live in Rails.cache (Solid Cache in production), so they
# are shared by all web replicas. GRAVAS_RATE_LIMIT_SCALE multiplies every
# limit (e.g. 2 doubles them; 0 turns them off, for load tests).
class Rack::Attack
  SCALE = Float(ENV.fetch("GRAVAS_RATE_LIMIT_SCALE", "1"), exception: false) || 1.0

  def self.limit(count) = [ (count * SCALE).ceil, 1 ].max

  # The logged-in user, from the Rails session.
  def self.user_id(req)
    req.env["rack.session"]&.[]("user_id")
  end

  Rack::Attack.enabled = SCALE.positive?
  Rack::Attack.cache.store = Rails.cache

  safelist("health and metrics") { |req| req.path == "/up" || req.path == "/metrics" }

  # Logins: each one costs forge API calls.
  throttle("auth/ip", limit: limit(30), period: 5.minutes) do |req|
    req.ip if req.path.start_with?("/auth/")
  end

  # Voting: about one decision per second at most, per person.
  throttle("votes/user", limit: limit(60), period: 1.minute) do |req|
    user_id(req) if req.post? && req.path.match?(%r{/matchup/(vote|skip)\z})
  end
  throttle("matchups/user", limit: limit(120), period: 1.minute) do |req|
    user_id(req) if req.get? && req.path.end_with?("/matchup")
  end

  # Webhooks are verified before any work; this caps floods per sender.
  throttle("webhooks/ip", limit: limit(600), period: 1.minute) do |req|
    req.ip if req.path.start_with?("/webhooks/")
  end

  # Everything else in the API.
  throttle("api/ip", limit: limit(600), period: 1.minute) do |req|
    req.ip if req.path.start_with?("/api/")
  end
  throttle("api/user", limit: limit(300), period: 1.minute) do |req|
    user_id(req) if req.path.start_with?("/api/")
  end

  self.throttled_responder = lambda do |request|
    match = request.env["rack.attack.match_data"] || {}
    retry_after = (match[:period] || 60) - ((match[:epoch_time] || Time.now.to_i) % (match[:period] || 60))
    body = { error: { code: "rate_limited", message: I18n.t("gravas.errors.rate_limited") } }.to_json
    [ 429, { "Content-Type" => "application/json", "Retry-After" => retry_after.to_s }, [ body ] ]
  end
end
