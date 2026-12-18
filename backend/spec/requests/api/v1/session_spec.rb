require "rails_helper"

RSpec.describe "/api/v1/session" do
  it "describes an anonymous visitor of a fresh instance" do
    get "/api/v1/session"
    expect(response.parsed_body).to include(
      "user" => nil, "forges" => [],
      "setup" => { "required" => true, "forge_configured" => false, "admin_exists" => false, "authorized" => false }
    )
    expect(response.parsed_body["csrf_token"]).to be_present
  end

  it "lists only enabled forges, without secrets" do
    create(:forge_instance)
    create(:forge_instance, :gitlab, enabled: false)
    get "/api/v1/session"
    expect(response.parsed_body["forges"]).to contain_exactly(
      { "id" => ForgeInstance.first.id, "kind" => "github", "name" => "GitHub", "base_url" => "https://github.com", "host" => "github.com" }
    )
  end

  it "logs out" do
    login_github(create(:forge_instance))
    delete "/api/v1/session"
    expect(response).to have_http_status(:no_content)
    get "/api/v1/session"
    expect(response.parsed_body["user"]).to be_nil
    expect(AuditEvent.last.action).to eq("user.logout")
  end
end

RSpec.describe "DELETE /api/v1/identities/:id" do
  let(:github) { create(:forge_instance) }

  it "unlinks a secondary identity" do
    user = login_github(github)
    other = create(:identity, user:, forge_instance: create(:forge_instance, :gitlab))
    delete "/api/v1/identities/#{other.id}"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("user", "identities").size).to eq(1)
  end

  it "keeps the last identity" do
    user = login_github(github)
    delete "/api/v1/identities/#{user.identities.sole.id}"
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.dig("error", "code")).to eq("last_identity")
  end

  it "cannot touch other users' identities" do
    login_github(github)
    foreign = create(:identity, forge_instance: github)
    delete "/api/v1/identities/#{foreign.id}"
    expect(response).to have_http_status(:not_found)
  end

  it "requires login" do
    delete "/api/v1/identities/1"
    expect(response).to have_http_status(:unauthorized)
  end
end
