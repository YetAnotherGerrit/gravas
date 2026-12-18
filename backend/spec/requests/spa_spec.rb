require "rails_helper"

RSpec.describe "SPA fallback" do
  let(:index) { Rails.root.join("tmp/spec-spa-index.html") }

  before do
    File.write(index, "<!doctype html><title>Gravas</title><div id=app></div>")
    allow(Rails.configuration.x).to receive(:spa_index).and_return(index.to_s)
  end

  after { FileUtils.rm_f(index) }

  it "serves index.html at the root without caching" do
    get "/"
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/html")
    expect(response.headers["Cache-Control"]).to eq("no-cache")
    expect(response.body).to include('<div id=app>')
  end

  it "serves index.html for deep client-side routes" do
    get "/projects/42/boards/7"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('<div id=app>')
  end

  it "explains when the frontend has not been built" do
    allow(Rails.configuration.x).to receive(:spa_index).and_return("/nonexistent/index.html")
    get "/"
    expect(response).to have_http_status(:not_found)
  end
end
