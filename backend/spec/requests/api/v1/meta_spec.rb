require "rails_helper"

RSpec.describe "GET /api/v1/meta" do
  it "reports instance info and a reachable database" do
    get "/api/v1/meta"

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include(
      "name" => "Gravas", "database" => "ok", "available_locales" => %w[en de],
      "source_url" => a_string_starting_with("https://")
    )
  end

  it "picks the locale from Accept-Language" do
    get "/api/v1/meta", headers: { "Accept-Language" => "fr-FR,de;q=0.8,en;q=0.5" }
    expect(response.parsed_body["locale"]).to eq("de")
  end

  it "prefers an explicit ?locale= parameter" do
    get "/api/v1/meta", params: { locale: "en" }, headers: { "Accept-Language" => "de" }
    expect(response.parsed_body["locale"]).to eq("en")
  end

  it "falls back to English for unsupported locales" do
    get "/api/v1/meta", headers: { "Accept-Language" => "fr" }
    expect(response.parsed_body["locale"]).to eq("en")
  end

  it "returns 503 when the database is unreachable" do
    allow(ActiveRecord::Base.connection).to receive(:select_value).and_raise(ActiveRecord::ConnectionNotEstablished)
    get "/api/v1/meta"
    expect(response).to have_http_status(:service_unavailable)
    expect(response.parsed_body["database"]).to eq("unavailable")
  end
end

RSpec.describe "Unknown API routes" do
  it "return a translated JSON 404 instead of the SPA" do
    get "/api/v1/nope", headers: { "Accept-Language" => "de" }
    expect(response).to have_http_status(:not_found)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body.dig("error", "message")).to eq("Nicht gefunden.")
  end
end
