Rails.application.routes.draw do
  # Liveness: 200 if the app booted. Used by container healthchecks and Traefik.
  get "up" => "rails/health#show", as: :rails_health_check

  # Forge OAuth (browser redirects, not JSON).
  scope "auth", controller: "auth" do
    get "callback", action: :callback, as: :auth_callback
    get "setup/github/callback", action: :github_manifest_callback, as: :github_manifest_callback
    post ":forge_instance_id", action: :start, as: :auth_start, constraints: { forge_instance_id: /\d+/ }
  end

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get "meta", to: "meta#show"

      resource :session, only: %i[show destroy]
      resources :identities, only: :destroy

      resource :setup, only: :show, controller: "setup" do
        post :unlock
        post :github_manifest
      end

      namespace :admin do
        resources :users, only: %i[index update]
        resources :forge_instances, only: %i[index create update destroy]
        resources :audit_events, only: :index
      end

      match "*path", to: "base#not_found", via: :all
    end
  end

  # Everything else is a client-side route of the Vue app.
  root "spa#index"
  get "*path", to: "spa#index", format: false,
    constraints: ->(req) { !req.path.start_with?("/api/", "/assets/", "/auth/", "/webhooks/") }
end
