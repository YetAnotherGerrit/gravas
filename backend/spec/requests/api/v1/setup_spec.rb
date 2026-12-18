require "rails_helper"

RSpec.describe "First-run setup" do
  def unlock(code = Setup.code)
    post "/api/v1/setup/unlock", params: { code: }
  end

  it "refuses a wrong setup code and records the attempt" do
    unlock("WRONG")
    expect(response).to have_http_status(:unprocessable_content)
    expect(AuditEvent.last.action).to eq("setup.unlock_failed")
  end

  it "keeps the wizard locked without the code" do
    post "/api/v1/setup/github_manifest"
    expect(response).to have_http_status(:forbidden)
    post "/api/v1/admin/forge_instances", params: { forge_instance: attributes_for(:forge_instance, :gitlab) }
    expect(response).to have_http_status(:unauthorized)
  end

  it "walks through GitHub App creation and the first admin login" do
    unlock
    expect(response.parsed_body).to include("authorized" => true)

    post "/api/v1/setup/github_manifest", params: { public: false, name: "Gravas Test" }
    body = response.parsed_body
    manifest = JSON.parse(body["manifest"])
    expect(manifest).to include("name" => "Gravas Test", "public" => false)
    state = Rack::Utils.parse_query(URI(body["action_url"]).query)["state"]

    stub_request(:post, "https://api.github.com/app-manifests/mcode/conversions")
      .to_return(status: 201, headers: { "Content-Type" => "application/json" },
        body: { id: 99, slug: "gravas-test", client_id: "Iv1.new", client_secret: "sec", pem: "PEM", webhook_secret: "wh" }.to_json)
    get "/auth/setup/github/callback", params: { code: "mcode", state: }
    expect(response).to redirect_to("/setup?github=created")

    forge = ForgeInstance.sole
    expect(forge).to have_attributes(kind: "github", app_id: 99, client_id: "Iv1.new", client_secret: "sec", private_key: "PEM")

    user = login_github(forge)
    expect(user).to be_instance_admin
    expect(Setup.required?).to be(false)

    get "/api/v1/session"
    expect(response.parsed_body["setup"]).to include("required" => false, "authorized" => false)
  end

  it "rejects the manifest callback with a wrong state" do
    unlock
    post "/api/v1/setup/github_manifest"
    get "/auth/setup/github/callback", params: { code: "x", state: "nope" }
    expect(response).to redirect_to("/setup?error=invalid_state")
    expect(ForgeInstance.count).to eq(0)
  end

  it "lets the unlocked wizard register a GitLab instance" do
    unlock
    post "/api/v1/admin/forge_instances", params: { forge_instance: attributes_for(:forge_instance, :gitlab) }
    expect(response).to have_http_status(:created)
    expect(response.parsed_body["forge_instance"]).to include("kind" => "gitlab", "client_secret_set" => true)
    expect(response.parsed_body["forge_instance"]).not_to have_key("client_secret")
  end

  it "closes the wizard once setup is complete" do
    create(:forge_instance)
    create(:user, :admin)
    unlock
    expect(response).to have_http_status(:conflict)
  end

  it "does not let a second visitor become admin" do
    forge = create(:forge_instance)
    create(:user, :admin)
    expect(login_github(forge)).not_to be_instance_admin
  end
end
