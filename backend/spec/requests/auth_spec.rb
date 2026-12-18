require "rails_helper"

RSpec.describe "Forge OAuth login" do
  let!(:github) { create(:forge_instance) }

  def session_json
    get "/api/v1/session"
    response.parsed_body
  end

  it "logs in with GitHub and creates the user" do
    stub_github_token
    stub_github_user

    post "/auth/#{github.id}", params: { return_to: "/projects" }
    expect(response).to have_http_status(:see_other).or have_http_status(:found)
    authorize = URI(response.location)
    expect("#{authorize.scheme}://#{authorize.host}#{authorize.path}").to eq("https://github.com/login/oauth/authorize")
    query = Rack::Utils.parse_query(authorize.query)
    expect(query["redirect_uri"]).to eq("http://www.example.com/auth/callback")

    get "/auth/callback", params: { code: "the-code", state: query["state"] }
    expect(response).to redirect_to("/projects")

    body = session_json
    expect(body.dig("user", "name")).to eq("The Octocat")
    expect(body.dig("user", "identities", 0)).to include("login" => "octocat", "forge" => "github.com")
    expect(body.dig("user", "identities", 0)).not_to have_key("access_token")
  end

  it "rejects a callback with a wrong state" do
    post "/auth/#{github.id}"
    get "/auth/callback", params: { code: "the-code", state: "forged" }
    expect(response).to redirect_to("/login?error=invalid_state")
    expect(session_json["user"]).to be_nil
  end

  it "rejects a callback without a started flow" do
    get "/auth/callback", params: { code: "x", state: "y" }
    expect(response).to redirect_to("/login?error=invalid_state")
  end

  it "rejects a replayed callback" do
    stub_github_token
    stub_github_user
    post "/auth/#{github.id}"
    state = Rack::Utils.parse_query(URI(response.location).query)["state"]
    get "/auth/callback", params: { code: "the-code", state: }
    delete "/api/v1/session", headers: { "X-CSRF-Token" => "ignored-in-test" }
    get "/auth/callback", params: { code: "the-code", state: }
    expect(response).to redirect_to("/login?error=invalid_state")
  end

  it "rejects an expired flow" do
    post "/auth/#{github.id}"
    state = Rack::Utils.parse_query(URI(response.location).query)["state"]
    travel 16.minutes
    get "/auth/callback", params: { code: "the-code", state: }
    expect(response).to redirect_to("/login?error=invalid_state")
  end

  it "reports a denied authorization" do
    post "/auth/#{github.id}"
    state = Rack::Utils.parse_query(URI(response.location).query)["state"]
    get "/auth/callback", params: { error: "access_denied", state: }
    expect(response).to redirect_to("/login?error=access_denied")
  end

  it "reports forge errors without leaking details" do
    stub_github_token(body: { error: "bad_verification_code" })
    expect(oauth_login(github)).to end_with("/login?error=forge_error")
  end

  it "ignores unsafe return_to values" do
    stub_github_token
    stub_github_user
    %w[//evil.example /\\evil.example https://evil.example].each do |target|
      expect(oauth_login(github, return_to: target)).to eq("http://www.example.com/")
    end
  end

  it "refuses disabled forges" do
    github.update!(enabled: false)
    post "/auth/#{github.id}"
    expect(response).to redirect_to("/login?error=unknown_forge")
  end

  it "rotates the session on login (no session fixation)" do
    get "/api/v1/session"
    before = cookies["_gravas_session"]
    login_github(github)
    expect(cookies["_gravas_session"]).not_to eq(before)
  end

  context "with GitLab" do
    let!(:gitlab) { create(:forge_instance, :gitlab) }

    it "logs in with PKCE" do
      stub_gitlab_token
      stub_gitlab_user
      post "/auth/#{gitlab.id}"
      query = Rack::Utils.parse_query(URI(response.location).query)
      expect(query["code_challenge_method"]).to eq("S256")

      get "/auth/callback", params: { code: "gl-code", state: query["state"] }
      expect(response).to redirect_to("/")
      expect(a_request(:post, "https://gitlab.example.org/oauth/token")
        .with(body: hash_including("code_verifier"))).to have_been_made
      expect(session_json.dig("user", "identities", 0, "login")).to eq("alice")
    end

    it "links a GitLab account to the logged-in GitHub user" do
      user = login_github(github)
      stub_gitlab_token
      stub_gitlab_user
      expect(oauth_login(gitlab, code: "gl-code", link: true)).to end_with("/account?linked=#{gitlab.id}")
      expect(user.identities.reload.map(&:login)).to contain_exactly("octocat", "alice")
    end

    it "explains when the account belongs to another user" do
      stub_gitlab_token
      stub_gitlab_user
      oauth_login(gitlab, code: "gl-code")          # alice's own user
      delete "/api/v1/session"
      login_github(github)
      expect(oauth_login(gitlab, code: "gl-code", link: true)).to end_with("/account?error=identity_taken")
    end
  end

  context "with CSRF protection on" do
    around do |example|
      ApplicationController.allow_forgery_protection = true
      example.run
    ensure
      ApplicationController.allow_forgery_protection = false
    end

    it "requires the token to start a login" do
      post "/auth/#{github.id}"
      expect(response).to redirect_to("/login?error=invalid_csrf_token")
    end

    it "starts a login with the token from /api/v1/session" do
      token = session_json["csrf_token"]
      post "/auth/#{github.id}", params: { authenticity_token: token }
      expect(response.location).to start_with("https://github.com/login/oauth/authorize")
    end

    it "requires the token header for API writes" do
      delete "/api/v1/session"
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("invalid_csrf_token")

      delete "/api/v1/session", headers: { "X-CSRF-Token" => session_json["csrf_token"] }
      expect(response).to have_http_status(:no_content)
    end
  end
end
