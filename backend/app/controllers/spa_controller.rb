# Serves the Vue app's index.html for every non-API browser route, so client-side
# routes like /projects/1 survive a reload. Hashed assets under /assets are served
# directly from public/ with immutable cache headers; index.html must never be cached.
class SpaController < ApplicationController
  def index
    path = Rails.configuration.x.spa_index
    if File.exist?(path)
      response.headers["Cache-Control"] = "no-cache"
      send_file path, type: "text/html; charset=utf-8", disposition: "inline"
    else
      render plain: I18n.t("gravas.errors.spa_missing"), status: :not_found
    end
  end
end
