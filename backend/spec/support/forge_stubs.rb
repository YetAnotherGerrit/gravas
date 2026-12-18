# WebMock stubs for the forge endpoints used in the OAuth flows.
module ForgeStubs
  def stub_github_token(code: "the-code", access_token: "gho_access", refresh_token: "ghr_refresh", body: nil)
    stub_request(:post, "https://github.com/login/oauth/access_token")
      .with(body: hash_including("code" => code))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: (body || { access_token:, token_type: "bearer", expires_in: 28_800,
                         refresh_token:, refresh_token_expires_in: 15_897_600 }).to_json)
  end

  def stub_github_user(access_token: "gho_access", id: 101, login: "octocat", name: "The Octocat", created_at: "2011-01-25T18:44:36Z")
    stub_request(:get, "https://api.github.com/user")
      .with(headers: { "Authorization" => "Bearer #{access_token}" })
      .to_return(status: 200, headers: { "Content-Type" => "application/json; charset=utf-8" },
        body: { id:, login:, name:, avatar_url: "https://avatars.example/#{id}", created_at: }.to_json)
  end

  def stub_gitlab_token(base: "https://gitlab.example.org", code: "gl-code", access_token: "gl_access")
    stub_request(:post, "#{base}/oauth/token")
      .with(body: hash_including("code" => code, "grant_type" => "authorization_code"))
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: { access_token:, token_type: "Bearer", expires_in: 7200, refresh_token: "gl_refresh", created_at: Time.now.to_i }.to_json)
  end

  def stub_gitlab_user(base: "https://gitlab.example.org", access_token: "gl_access", id: 7, username: "alice")
    stub_request(:get, "#{base}/api/v4/user")
      .with(headers: { "Authorization" => "Bearer #{access_token}" })
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
        body: { id:, username:, name: username.capitalize, avatar_url: nil, created_at: "2020-05-01T10:00:00.000Z" }.to_json)
  end

  # Runs the browser side of the OAuth login: POST /auth/:id, then the callback
  # with the state the app generated. Returns the callback response's location.
  def oauth_login(forge, code: "the-code", link: false, return_to: nil)
    post "/auth/#{forge.id}", params: { link: link ? "1" : nil, return_to: }.compact
    state = Rack::Utils.parse_query(URI(response.location).query)["state"]
    get "/auth/callback", params: { code:, state: }
    response.location
  end

  # Logs in as a fresh GitHub user (stubs included).
  def login_github(forge, id: 101, login: "octocat")
    stub_github_token(code: "code-#{id}", access_token: "tok-#{id}")
    stub_github_user(access_token: "tok-#{id}", id:, login:)
    oauth_login(forge, code: "code-#{id}")
    Identity.find_by!(forge_instance: forge, forge_uid: id.to_s).user
  end
end

RSpec.configure { |c| c.include ForgeStubs }
