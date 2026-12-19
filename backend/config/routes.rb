Rails.application.routes.draw do
  # Liveness: 200 if the app booted. Used by container healthchecks and Traefik.
  get "up" => "rails/health#show", as: :rails_health_check
  # Prometheus (needs GRAVAS_METRICS_TOKEN).
  get "metrics" => "metrics#show"

  # Forge OAuth (browser redirects, not JSON).
  scope "auth", controller: "auth" do
    get "callback", action: :callback, as: :auth_callback
    get "setup/github/callback", action: :github_manifest_callback, as: :github_manifest_callback
    post ":forge_instance_id", action: :start, as: :auth_start, constraints: { forge_instance_id: /\d+/ }
  end

  # Forge webhooks (authenticated by signature / secret token, no session).
  scope "webhooks", module: "webhooks", as: "webhooks" do
    post "github(/:forge_instance_id)", to: "github#create", as: :github, constraints: { forge_instance_id: /\d+/ }
    post "gitlab/:forge_instance_id", to: "gitlab#create", as: :gitlab, constraints: { forge_instance_id: /\d+/ }
  end

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get "meta", to: "meta#show"

      resource :session, only: %i[show destroy]
      resources :identities, only: :destroy
      resource :account, only: %i[show destroy]

      resource :setup, only: :show, controller: "setup" do
        post :unlock
        post :github_manifest
      end

      get "forge_instances/:forge_instance_id/repositories", to: "available_repositories#index",
        as: :available_repositories

      # Boards the current user can see, across projects, with their voting progress.
      resources :boards, only: :index

      resources :projects, param: :slug, only: %i[index show create update destroy] do
        scope module: "projects" do
          resources :repositories, only: %i[index create destroy] do
            member do
              post :sync
              post :webhook
            end
          end
          resources :admins, only: %i[index create destroy]
          resource :facets, only: :show
          resource :weights, only: %i[show update] do
            put "voters/:user_id", action: :override, as: :override
            post "voters/:user_id/void", action: :void, as: :void
            post "voters/:user_id/restore", action: :restore, as: :restore
          end
          resources :invites, only: %i[index create destroy]
          resources :boards, only: %i[index show create update destroy] do
            post :preview, on: :collection
            get :issues, on: :member
            get :versions, on: :member
            post "versions/:number/revert", on: :member, action: :revert, as: :revert
            post :ranking_preview, on: :member
            post :writeback, on: :member
            get :writeback_options, on: :member
            resources :exclusions, only: %i[create destroy], param: :issue_id
            resource :ranking, only: :show
            resource :matchup, only: :show do
              post :vote
              post :skip
            end
          end
        end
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
