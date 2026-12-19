require "rails_helper"

RSpec.describe Forge::Github::Adapter, "repositories and issues" do
  let(:forge) { github_forge }
  let(:adapter) { forge.adapter }
  let(:repository) { create(:repository, forge_instance: forge, forge_repo_id: "555", full_path: "acme/app", installation_id: 77) }

  around do |example|
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    example.run
  ensure
    Rails.cache = original
  end

  it "lists issues across pages with an installation token, skipping pull requests" do
    stub_installation_token
    stub_request(:get, "https://api.github.com/repositories/555/issues")
      .with(query: hash_including("state" => "all", "since" => "2026-01-01T00:00:00Z"),
        headers: { "Authorization" => "Bearer ghs_installation" })
      .to_return(status: 200, headers: json_headers("ETag" => 'W/"e1"',
        "Link" => '<https://api.github.com/repositories/555/issues?page=2&per_page=100>; rel="next"'),
        body: [ gh_issue(id: 1, labels: %w[bug]), gh_issue(id: 2, pull_request: { "url" => "x" }) ].to_json)
    stub_request(:get, "https://api.github.com/repositories/555/issues?page=2&per_page=100")
      .to_return(status: 200, headers: json_headers, body: [ gh_issue(id: 3, type: { "name" => "Bug", "color" => "red" }) ].to_json)

    page = adapter.list_issues(repository, since: Time.utc(2026, 1, 1))
    expect(page.issues.map(&:forge_issue_id)).to eq(%w[1 2 3])
    expect(page.issues.map(&:skip)).to eq([ false, true, false ])
    expect(page.issues.first).to have_attributes(labels: [ { name: "bug", color: "#d73a4a" } ], reactions: 2, state: "open")
    expect(page.issues.last).to have_attributes(issue_type: "Bug", issue_type_color: "#d1242f")
    expect(page.issues.first.issue_type_color).to be_nil
    expect(page.etag).to eq('W/"e1"')
  end

  it "caches the installation token" do
    token_stub = stub_installation_token
    stub_request(:get, %r{api.github.com/repositories/555/issues}).to_return(status: 200, headers: json_headers, body: "[]")
    2.times { adapter.list_issues(repository) }
    expect(token_stub).to have_been_requested.once
  end

  it "returns not_modified for a matching ETag" do
    stub_installation_token
    stub_request(:get, %r{api.github.com/repositories/555/issues}).with(headers: { "If-None-Match" => 'W/"e1"' })
      .to_return(status: 304)
    expect(adapter.list_issues(repository, etag: 'W/"e1"')).to have_attributes(not_modified: true, issues: [])
  end

  it "raises RateLimited with the reset time" do
    stub_installation_token
    reset = 10.minutes.from_now.to_i
    stub_request(:get, %r{api.github.com/repositories/555/issues})
      .to_return(status: 403, headers: json_headers("X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => reset.to_s), body: "{}")
    expect { adapter.list_issues(repository) }.to raise_error(Forge::RateLimited) { |e| expect(e.reset_at.to_i).to eq(reset) }
  end

  it "finds the app installation of a repository" do
    stub_request(:get, "https://api.github.com/repos/acme/app/installation").to_return(status: 200, headers: json_headers, body: { id: 99 }.to_json)
    repo = Repository.new(forge_instance: forge, full_path: "acme/app")
    adapter.prepare_repository(repo)
    expect(repo.installation_id).to eq(99)
  end

  it "refuses repositories without the app installed" do
    stub_request(:get, "https://api.github.com/repos/acme/app/installation").to_return(status: 404, body: "")
    expect { adapter.prepare_repository(Repository.new(forge_instance: forge, full_path: "acme/app")) }
      .to raise_error(Forge::NotAccessible, /not installed/)
  end

  it "lists repositories of the user's installations with admin flags" do
    identity = create(:identity, forge_instance: forge, access_token: "user-tok")
    stub_request(:get, "https://api.github.com/user/installations?per_page=100")
      .to_return(status: 200, headers: json_headers, body: { installations: [ { id: 77 } ] }.to_json)
    stub_request(:get, "https://api.github.com/user/installations/77/repositories?per_page=100")
      .to_return(status: 200, headers: json_headers, body: { repositories: [
        { id: 1, full_name: "acme/zeta", html_url: "https://github.com/acme/zeta", private: false, permissions: { admin: false } },
        { id: 2, full_name: "acme/app", html_url: "https://github.com/acme/app", private: true, permissions: { admin: true } }
      ] }.to_json)

    repos = adapter.list_repositories(identity, query: "a")
    expect(repos.map { [ it.full_path, it.admin, it.private ] }).to eq([ [ "acme/app", true, true ], [ "acme/zeta", false, false ] ])
  end
end

RSpec.describe Forge::Gitlab::Adapter, "repositories and issues" do
  let(:forge) { create(:forge_instance, :gitlab) }
  let(:identity) { create(:identity, forge_instance: forge, access_token: "gl-tok", scopes: "read_user read_api") }
  let(:repository) { create(:repository, forge_instance: forge, forge_repo_id: "42", full_path: "g/p", connected_by: identity) }

  it "lists issues with the connecting admin's token and maps them" do
    stub_request(:get, "https://gitlab.example.org/api/v4/projects/42/issues")
      .with(query: hash_including("scope" => "all", "with_labels_details" => "true"), headers: { "Authorization" => "Bearer gl-tok" })
      .to_return(status: 200, headers: json_headers("Link" => '<https://gitlab.example.org/api/v4/projects/42/issues?page=2>; rel="next"'),
        body: [ gl_issue(id: 1, labels: %w[feature]), gl_issue(id: 2, confidential: true) ].to_json)
    stub_request(:get, "https://gitlab.example.org/api/v4/projects/42/issues?page=2")
      .to_return(status: 200, headers: json_headers, body: [ gl_issue(id: 3, state: "closed") ].to_json)

    issues = forge.adapter.list_issues(repository).issues
    expect(issues.map(&:forge_issue_id)).to eq(%w[1 2 3])
    expect(issues.first).to have_attributes(labels: [ { name: "feature", color: "#428BCA" } ], milestone: "v1",
      assignees: [ "alice" ], author: "bob", reactions: 3, state: "open", issue_type: "issue", issue_type_color: nil)
    expect(issues[1].skip).to be(true)
    expect(issues[2].state).to eq("closed")
  end

  it "fails clearly when nobody's token is connected" do
    repository.update!(connected_by: nil)
    expect { forge.adapter.list_issues(repository) }.to raise_error(Forge::NotAccessible, /no connected GitLab account/)
  end

  it "manages webhooks only with the api scope" do
    expect(forge.adapter.manages_webhooks?(identity)).to be(false)
    identity.update!(scopes: "read_user read_api api")
    expect(forge.adapter.manages_webhooks?(identity)).to be(true)
  end

  it "creates a project hook with the secret token" do
    hook = stub_request(:post, "https://gitlab.example.org/api/v4/projects/42/hooks")
      .with(body: hash_including("url" => "https://g.example/webhooks/gitlab/1", "token" => "s3cret", "issues_events" => true))
      .to_return(status: 201, headers: json_headers, body: { id: 9 }.to_json)
    expect(forge.adapter.create_webhook(repository, url: "https://g.example/webhooks/gitlab/1", secret: "s3cret")).to eq("9")
    expect(hook).to have_been_requested
  end

  it "asks for the api scope on top of the configured scopes when elevating" do
    url = forge.adapter.authorize_url(redirect_uri: "r", state: "s", extra_scopes: [ "api" ])
    expect(Rack::Utils.parse_query(URI(url).query)["scope"]).to eq("read_user read_api api")
  end

  it "reports maintainer access as admin" do
    stub_request(:get, "https://gitlab.example.org/api/v4/projects/g%2Fp")
      .to_return(status: 200, headers: json_headers, body: { id: 42, path_with_namespace: "g/p", web_url: "https://gitlab.example.org/g/p",
        visibility: "internal", permissions: { project_access: { access_level: 30 }, group_access: { access_level: 40 } } }.to_json)
    expect(forge.adapter.fetch_repository(identity, "g/p")).to have_attributes(admin: true, private: true, forge_repo_id: "42")
  end
end
