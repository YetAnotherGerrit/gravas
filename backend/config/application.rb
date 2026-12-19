require_relative "boot"
require_relative "../lib/boot/request_metrics"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Gravas
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets boot tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    config.time_zone = "UTC"

    # English and German in v1. The SPA sends Accept-Language; see ApplicationController.
    config.i18n.available_locales = %i[en de]
    config.i18n.default_locale = :en
    config.i18n.fallbacks = [ :en ]

    config.x.version = ENV.fetch("GRAVAS_VERSION", "dev")

    # AGPL-3.0 section 13: users interacting over the network must be offered the
    # source. Operators running a modified version must point this at their fork.
    config.x.source_url = ENV.fetch("GRAVAS_SOURCE_URL", "https://github.com/YetAnotherGerrit/gravas")

    # The Vue build's index.html. Kept outside public/ so it is not served with the
    # long-lived cache headers of the hashed assets (see SpaController).
    config.x.spa_index = ENV.fetch("GRAVAS_SPA_INDEX", Rails.root.join("spa/index.html").to_s)

    # Background jobs (sync, recompute, write-back) run in the separate `jobs` service.
    config.active_job.queue_adapter = :solid_queue

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # The SPA authenticates with an encrypted session cookie (stateless web nodes,
    # no sticky sessions) and sends the CSRF token as X-CSRF-Token.
    # SameSite=Lax keeps the cookie on the top-level redirect back from the forge.
    config.session_store :cookie_store, key: "_gravas_session", same_site: :lax,
      httponly: true, expire_after: 30.days
    config.middleware.use ActionDispatch::Cookies
    config.middleware.use config.session_store, config.session_options
    # Rack::Attack inserts itself (after the session, so limits can count per user).
    config.middleware.insert_before 0, RequestMetrics::Middleware
  end
end
