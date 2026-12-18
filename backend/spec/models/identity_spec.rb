require "rails_helper"

RSpec.describe Identity do
  let(:identity) { create(:identity, access_token: "old", refresh_token: "r1", token_expires_at: 1.minute.ago) }

  it "returns a still-valid token without refreshing" do
    identity.update!(token_expires_at: 1.hour.from_now)
    expect(identity.fresh_access_token!).to eq("old")
  end

  it "refreshes an expired token and keeps the new refresh token" do
    stub_request(:post, "https://github.com/login/oauth/access_token")
      .with(body: hash_including("grant_type" => "refresh_token", "refresh_token" => "r1"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: { access_token: "new", refresh_token: "r2", expires_in: 28_800 }.to_json)

    expect(identity.fresh_access_token!).to eq("new")
    expect(identity.reload).to have_attributes(access_token: "new", refresh_token: "r2")
    expect(identity.token_expires_at).to be > 7.hours.from_now
  end

  it "asks for a new login when there is no refresh token" do
    identity.update!(refresh_token: nil)
    expect { identity.fresh_access_token! }.to raise_error(Forge::OAuthError) { |e| expect(e.code).to eq("reauth_required") }
  end

  it "builds the GRAVAS_INSTANCE_ADMINS handle" do
    expect(build(:identity, login: "octocat").handle).to eq("github.com:octocat")
  end
end

RSpec.describe ForgeInstance do
  it "derives the github.com API URL" do
    expect(create(:forge_instance).api_url).to eq("https://api.github.com")
  end

  it "normalizes trailing slashes and enforces unique base URLs" do
    create(:forge_instance, :gitlab, base_url: "https://gitlab.example.org/")
    dup = build(:forge_instance, :gitlab, base_url: "https://gitlab.example.org")
    expect(dup).not_to be_valid
  end

  it "requires https in production" do
    allow(Rails.env).to receive(:local?).and_return(false)
    forge = build(:forge_instance, :gitlab, base_url: "http://gitlab.internal")
    expect(forge).not_to be_valid
    expect(forge.errors[:base_url]).to include("must use https://")
  end

  it "never stores secrets in plain text" do
    create(:forge_instance)
    row = ForgeInstance.connection.select_one("SELECT client_secret, private_key, webhook_secret FROM forge_instances")
    expect(row.values.join).not_to include("client-secret", "hook-secret", "fake")
  end
end
