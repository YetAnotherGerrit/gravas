require "rails_helper"

RSpec.describe "Instance admin API" do
  let(:github) { create(:forge_instance) }

  def login_admin
    login_github(github).tap { it.update!(instance_admin: true) }
  end

  it "is closed to anonymous visitors and regular users" do
    get "/api/v1/admin/users"
    expect(response).to have_http_status(:unauthorized)

    login_github(github)
    %w[users forge_instances audit_events].each do |path|
      get "/api/v1/admin/#{path}"
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "users" do
    it "lists and searches users by name or login" do
      login_admin
      create(:identity, login: "zoe-lin", user: create(:user, name: "Zoë"), forge_instance: github)
      get "/api/v1/admin/users", params: { q: "zoe" }
      expect(response.parsed_body["users"].map { it["name"] }).to eq([ "Zoë" ])
      expect(response.parsed_body["total"]).to eq(1)
    end

    it "grants and revokes instance admin, keeping at least one" do
      me = login_admin
      other = create(:user)

      patch "/api/v1/admin/users/#{other.id}", params: { user: { instance_admin: true } }
      expect(other.reload).to be_instance_admin
      patch "/api/v1/admin/users/#{other.id}", params: { user: { instance_admin: false } }
      expect(other.reload).not_to be_instance_admin

      patch "/api/v1/admin/users/#{me.id}", params: { user: { instance_admin: false } }
      expect(response.parsed_body.dig("error", "code")).to eq("last_admin")
      expect(me.reload).to be_instance_admin
      expect(AuditEvent.where(action: %w[admin.granted admin.revoked]).count).to be >= 2
    end
  end

  describe "forge instances" do
    it "creates, updates and deletes a GitLab forge with write-only secrets" do
      login_admin
      post "/api/v1/admin/forge_instances", params: { forge_instance: attributes_for(:forge_instance, :gitlab) }
      id = response.parsed_body.dig("forge_instance", "id")

      patch "/api/v1/admin/forge_instances/#{id}", params: { forge_instance: { name: "Our GitLab", client_secret: "" } }
      expect(response.parsed_body["forge_instance"]).to include("name" => "Our GitLab", "client_secret_set" => true)
      expect(ForgeInstance.find(id).client_secret).to eq("client-secret")

      get "/api/v1/admin/forge_instances"
      expect(response.parsed_body.to_s).not_to include("client-secret")
      expect(response.parsed_body["callback_url"]).to eq("http://www.example.com/auth/callback")

      delete "/api/v1/admin/forge_instances/#{id}"
      expect(response).to have_http_status(:no_content)
    end

    it "reports validation errors per field" do
      login_admin
      post "/api/v1/admin/forge_instances", params: { forge_instance: { kind: "gitlab", base_url: "not a url" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "fields").keys).to include("base_url", "name", "client_id")
    end

    it "refuses to delete a forge with linked accounts" do
      login_admin
      delete "/api/v1/admin/forge_instances/#{github.id}"
      expect(response.parsed_body.dig("error", "code")).to eq("forge_in_use")
    end
  end

  it "shows the audit log, newest first" do
    login_admin
    get "/api/v1/admin/audit_events"
    actions = response.parsed_body["audit_events"].map { it["action"] }
    expect(actions.first).to eq("user.login")
    expect(actions).to include("user.created")
  end
end
