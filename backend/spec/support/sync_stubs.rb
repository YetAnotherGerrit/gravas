# Stubs and payload builders for repository/issue sync specs.
module SyncStubs
  TEST_RSA_KEY = OpenSSL::PKey::RSA.new(2048)

  def github_forge(**attrs)
    create(:forge_instance, private_key: TEST_RSA_KEY.to_pem, app_id: 4242, **attrs)
  end

  def stub_installation_token(installation_id: 77, token: "ghs_installation")
    stub_request(:post, "https://api.github.com/app/installations/#{installation_id}/access_tokens")
      .with { |req| JWT.decode(req.headers["Authorization"].delete_prefix("Bearer "), TEST_RSA_KEY.public_key, true, algorithm: "RS256") }
      .to_return(status: 201, headers: json_headers, body: { token:, expires_at: 1.hour.from_now.iso8601 }.to_json)
  end

  def gh_issue(id:, number: id, title: "Issue #{id}", labels: [], state: "open", updated_at: "2026-01-01T00:00:00Z", **extra)
    {
      "id" => id, "number" => number, "title" => title, "body" => "Body **#{id}**", "state" => state,
      "labels" => labels.map { { "name" => it, "color" => "d73a4a" } },
      "assignees" => [], "user" => { "login" => "reporter" }, "milestone" => nil,
      "reactions" => { "+1" => 2 }, "html_url" => "https://github.com/acme/app/issues/#{number}",
      "created_at" => "2025-01-01T00:00:00Z", "updated_at" => updated_at, "closed_at" => nil
    }.merge(extra.stringify_keys)
  end

  def gl_issue(id:, iid: id, title: "GL #{id}", labels: [], state: "opened", updated_at: "2026-01-01T00:00:00Z", **extra)
    {
      "id" => id, "iid" => iid, "title" => title, "description" => "desc", "state" => state,
      "labels" => labels.map { { "name" => it, "color" => "#428BCA" } }, "issue_type" => "issue",
      "assignees" => [ { "username" => "alice" } ], "author" => { "username" => "bob" }, "milestone" => { "title" => "v1" },
      "upvotes" => 3, "web_url" => "https://gitlab.example.org/g/p/-/issues/#{iid}", "confidential" => false,
      "created_at" => "2025-01-01T00:00:00Z", "updated_at" => updated_at, "closed_at" => nil
    }.merge(extra.stringify_keys)
  end

  def json_headers(extra = {})
    { "Content-Type" => "application/json; charset=utf-8" }.merge(extra)
  end
end

RSpec.configure { |c| c.include SyncStubs }
