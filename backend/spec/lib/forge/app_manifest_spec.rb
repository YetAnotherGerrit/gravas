require "rails_helper"

RSpec.describe Forge::Github::AppManifest do
  it "describes a GitHub App with webhooks for a public host" do
    manifest = described_class.new(base_url: "https://gravas.example.org").to_h
    expect(manifest).to include(
      name: "Gravas gravas.example.org",
      redirect_url: "https://gravas.example.org/auth/setup/github/callback",
      callback_urls: [ "https://gravas.example.org/auth/callback" ],
      hook_attributes: { url: "https://gravas.example.org/webhooks/github", active: true },
      public: true
    )
    expect(manifest[:default_permissions]).to include(issues: "write", members: "read", metadata: "read")
    expect(manifest[:default_events]).to include("issues", "label", "membership")
  end

  it "skips webhooks for localhost" do
    manifest = described_class.new(base_url: "http://localhost:5173")
    expect(manifest.webhooks?).to be(false)
    expect(manifest.to_h).not_to have_key(:hook_attributes)
    expect(manifest.to_h).not_to have_key(:default_events)
  end

  it "caps the name at GitHub's 34 characters" do
    manifest = described_class.new(base_url: "https://a-very-long-hostname-for-gravas.example.org")
    expect(manifest.to_h[:name].length).to eq(34)
  end

  it "posts to the organization's settings when one is given" do
    url = described_class.new(base_url: "https://g.example", organization: "my org").action_url(state: "st")
    expect(url).to eq("https://github.com/organizations/my%20org/settings/apps/new?state=st")
  end

  it "converts the redirect code into app credentials" do
    stub_request(:post, "https://api.github.com/app-manifests/abc/conversions")
      .to_return(status: 201, headers: { "Content-Type" => "application/json" },
        body: { id: 1, slug: "gravas-x", client_id: "Iv1.x", client_secret: "s", pem: "PEM", webhook_secret: "w" }.to_json)
    expect(described_class.convert("abc")).to include("id" => 1, "client_id" => "Iv1.x")
  end

  it "raises when GitHub rejects the code" do
    stub_request(:post, "https://api.github.com/app-manifests/old/conversions").to_return(status: 404, body: "")
    expect { described_class.convert("old") }.to raise_error(Forge::OAuthError)
  end
end
