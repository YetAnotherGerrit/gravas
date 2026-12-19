require "rails_helper"

RSpec.describe "Hardening" do
  def json = response.parsed_body

  describe "rate limits" do
    around do |example|
      store = Rack::Attack.cache.store
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      example.run
    ensure
      Rack::Attack.cache.store = store
    end

    it "limits logins per IP and answers 429 with Retry-After" do
      forge = github_forge
      30.times { post "/auth/#{forge.id}" }
      expect(response).to have_http_status(:redirect)
      post "/auth/#{forge.id}"
      expect(response).to have_http_status(:too_many_requests)
      expect(response.headers["Retry-After"].to_i).to be_between(1, 300)
      expect(json.dig("error", "code")).to eq("rate_limited")
    end

    it "limits voting per user" do
      user = login_github(github_forge)
      project = create(:project)
      board = create(:board, project:)
      60.times { post "/api/v1/projects/#{project.slug}/boards/#{board.id}/matchup/vote", params: { token: "x", choice: "tie" } }
      expect(response.status).not_to eq(429)
      post "/api/v1/projects/#{project.slug}/boards/#{board.id}/matchup/vote", params: { token: "x", choice: "tie" }
      expect(response).to have_http_status(:too_many_requests)
      expect(user).to be_present
    end

    it "never limits the health check" do
      700.times { get "/up" }
      expect(response).to have_http_status(:ok)
    end
  end

  describe "metrics" do
    it "is off without a token and needs the token" do
      get "/metrics"
      expect(response).to have_http_status(:not_found)

      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("GRAVAS_METRICS_TOKEN").and_return("s3cret")
      get "/metrics", headers: { "Authorization" => "Bearer wrong" }
      expect(response).to have_http_status(:unauthorized)

      create(:board)
      get "/api/v1/meta"
      get "/metrics", headers: { "Authorization" => "Bearer s3cret" }
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("gravas_boards 1.0", "gravas_jobs_ready", "gravas_recompute_lag_seconds 0.0")
      expect(response.body).to match(/gravas_http_requests_total\{endpoint="api\/v1\/meta#show",method="GET",status="200"\} \d/)
    end
  end

  it "sends a strict content security policy with the app" do
    dir = Rails.root.join("tmp/spec-spa")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("index.html"), "<!doctype html><title>Gravas</title>")
    allow(Rails.configuration.x).to receive(:spa_index).and_return(dir.join("index.html").to_s)
    get "/projects/x"
    policy = response.headers["Content-Security-Policy"]
    expect(policy).to include("script-src 'self'", "style-src 'self'", "frame-ancestors 'none'", "object-src 'none'")
    expect(policy).not_to include("unsafe-inline")
  end
end
