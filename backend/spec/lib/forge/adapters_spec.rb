require "rails_helper"

RSpec.describe Forge::Github::Adapter do
  let(:forge) { build(:forge_instance) }
  let(:adapter) { forge.adapter }

  it "builds the authorize URL" do
    url = URI(adapter.authorize_url(redirect_uri: "https://g.example/auth/callback", state: "s1"))
    query = Rack::Utils.parse_query(url.query)
    expect(url.to_s).to start_with("https://github.com/login/oauth/authorize?")
    expect(query).to include("client_id" => "Iv1.client", "redirect_uri" => "https://g.example/auth/callback", "state" => "s1")
  end

  it "exchanges the code for expiring tokens" do
    stub_github_token
    freeze_time do
      token = adapter.exchange_code(code: "the-code", redirect_uri: "https://g.example/auth/callback")
      expect(token).to have_attributes(access_token: "gho_access", refresh_token: "ghr_refresh",
        expires_at: 8.hours.from_now)
    end
  end

  it "raises an OAuthError for GitHub's 200-with-error responses" do
    stub_github_token(body: { error: "bad_verification_code", error_description: "The code is incorrect or expired." })
    expect { adapter.exchange_code(code: "the-code", redirect_uri: "x") }
      .to raise_error(Forge::OAuthError) { |e| expect(e.code).to eq("bad_verification_code") }
  end

  it "raises a RequestError when GitHub is down" do
    stub_request(:post, "https://github.com/login/oauth/access_token").to_return(status: 502, body: "Bad gateway")
    expect { adapter.exchange_code(code: "c", redirect_uri: "x") }.to raise_error(Forge::RequestError, /502/)
  end

  it "refreshes a token" do
    stub_request(:post, "https://github.com/login/oauth/access_token")
      .with(body: hash_including("grant_type" => "refresh_token", "refresh_token" => "old"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: { access_token: "new", refresh_token: "new-r", expires_in: 28_800 }.to_json)
    expect(adapter.refresh_token("old")).to have_attributes(access_token: "new", refresh_token: "new-r")
  end

  it "maps the user profile" do
    stub_github_user
    profile = adapter.fetch_profile("gho_access")
    expect(profile).to have_attributes(uid: "101", login: "octocat", name: "The Octocat")
    expect(profile.account_created_at).to eq(Time.utc(2011, 1, 25, 18, 44, 36))
  end
end

RSpec.describe Forge::Gitlab::Adapter do
  let(:forge) { build(:forge_instance, :gitlab) }
  let(:adapter) { forge.adapter }

  it "derives the API URL and default scopes" do
    forge.validate
    expect(forge.api_url).to eq("https://gitlab.example.org/api/v4")
    expect(forge.scopes).to eq("read_user read_api")
  end

  it "uses PKCE in the authorize URL" do
    query = Rack::Utils.parse_query(URI(adapter.authorize_url(redirect_uri: "r", state: "s", code_challenge: "ch")).query)
    expect(query).to include("response_type" => "code", "code_challenge" => "ch", "code_challenge_method" => "S256",
      "scope" => "read_user read_api")
  end

  it "sends the PKCE verifier with the code exchange" do
    forge.validate
    stub = stub_request(:post, "https://gitlab.example.org/oauth/token")
      .with(body: hash_including("code_verifier" => "ver", "code" => "gl-code"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: { access_token: "a", expires_in: 7200 }.to_json)
    adapter.exchange_code(code: "gl-code", redirect_uri: "r", code_verifier: "ver")
    expect(stub).to have_been_requested
  end

  it "maps the user profile" do
    forge.validate
    stub_gitlab_user
    expect(adapter.fetch_profile("gl_access")).to have_attributes(uid: "7", login: "alice")
  end

  it "raises an OAuthError for invalid_grant" do
    stub_request(:post, "https://gitlab.example.org/oauth/token")
      .to_return(status: 400, headers: { "Content-Type" => "application/json" },
        body: { error: "invalid_grant", error_description: "The provided authorization grant is invalid" }.to_json)
    expect { adapter.exchange_code(code: "x", redirect_uri: "r") }
      .to raise_error(Forge::OAuthError) { |e| expect(e.code).to eq("invalid_grant") }
  end
end
