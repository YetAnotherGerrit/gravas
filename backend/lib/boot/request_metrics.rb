require "prometheus/client"

# Request counts and durations of this process, for GET /metrics. Loaded at
# boot (not autoloaded) because it is middleware.
module RequestMetrics
  REGISTRY = Prometheus::Client::Registry.new
  REQUESTS = REGISTRY.counter(:gravas_http_requests_total, docstring: "HTTP requests by endpoint and status",
    labels: %i[endpoint method status])
  DURATION = REGISTRY.histogram(:gravas_http_request_duration_seconds, docstring: "HTTP request duration by endpoint",
    labels: %i[endpoint], buckets: [ 0.01, 0.025, 0.05, 0.1, 0.15, 0.2, 0.3, 0.5, 1, 2.5, 5 ])

  # Rack middleware: counts and times every request.
  class Middleware
    def initialize(app) = @app = app

    def call(env)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      status, headers, body = @app.call(env)
      record(env, status, started)
      [ status, headers, body ]
    rescue StandardError
      record(env, 500, started)
      raise
    end

    private

    def record(env, status, started)
      params = env["action_dispatch.request.path_parameters"] || {}
      endpoint = params[:controller] ? "#{params[:controller]}##{params[:action]}" : "other"
      REQUESTS.increment(labels: { endpoint:, method: env["REQUEST_METHOD"], status: status.to_i / 100 * 100 })
      DURATION.observe(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, labels: { endpoint: })
    rescue StandardError => e
      Rails.logger&.warn("metrics: #{e.message}")
    end
  end
end
