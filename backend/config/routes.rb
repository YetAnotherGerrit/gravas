Rails.application.routes.draw do
  # Liveness: 200 if the app booted. Used by container healthchecks and Traefik.
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get "meta", to: "meta#show"
      match "*path", to: "base#not_found", via: :all
    end
  end

  # Everything else is a client-side route of the Vue app.
  root "spa#index"
  get "*path", to: "spa#index", format: false,
    constraints: ->(req) { !req.path.start_with?("/api/", "/assets/") }
end
