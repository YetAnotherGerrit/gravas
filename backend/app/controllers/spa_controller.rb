# Serves the Vue app's index.html for every non-API browser route, so client-side
# routes like /projects/1 survive a reload. Hashed assets under /assets are served
# directly from public/ with immutable cache headers; index.html must never be cached.
class SpaController < ApplicationController
  # Strict: only the app's own scripts and styles, nothing inline. Avatars
  # come from the forges; login forms lead to them.
  CONTENT_SECURITY_POLICY = [
    "default-src 'self'", "script-src 'self'", "style-src 'self'", "img-src 'self' data: https:",
    "connect-src 'self'", "font-src 'self'", "object-src 'none'", "base-uri 'none'",
    "frame-ancestors 'none'", "form-action 'self' https:#{' http:' unless Rails.env.production?}"
  ].join("; ").freeze

  def index
    path = Rails.configuration.x.spa_index
    if File.exist?(path)
      response.headers["Cache-Control"] = "no-cache"
      response.headers["Content-Security-Policy"] = CONTENT_SECURITY_POLICY
      send_file path, type: "text/html; charset=utf-8", disposition: "inline"
    else
      render plain: I18n.t("gravas.errors.spa_missing"), status: :not_found
    end
  end
end
