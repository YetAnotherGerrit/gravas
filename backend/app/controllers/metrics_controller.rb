# Prometheus scrape endpoint. Off unless GRAVAS_METRICS_TOKEN is set;
# Prometheus sends it as `Authorization: Bearer <token>`.
class MetricsController < ActionController::API
  def show
    expected = ENV["GRAVAS_METRICS_TOKEN"].to_s
    return head :not_found if expected.empty?

    given = request.authorization.to_s.delete_prefix("Bearer ")
    return head :unauthorized unless ActiveSupport::SecurityUtils.secure_compare(given, expected)

    render plain: Metrics.text, content_type: "text/plain; version=0.0.4"
  end
end
