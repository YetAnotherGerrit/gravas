require "rails_helper"

RSpec.describe "Webhooks" do
  include ActiveJob::TestHelper

  describe "GitHub" do
    let(:forge) { github_forge(webhook_secret: "hook-secret") }
    let(:project) { create(:project) }
    let(:repository) { create(:repository, forge_instance: forge, forge_repo_id: "555") }
    let!(:board) { create(:board, project:) }

    before { project.project_repositories.create!(repository:) }

    def deliver(event, payload, secret: "hook-secret")
      body = payload.to_json
      signature = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, body)}"
      post "/webhooks/github", params: body,
        headers: { "Content-Type" => "application/json", "X-GitHub-Event" => event, "X-Hub-Signature-256" => signature }
    end

    it "rejects deliveries with a wrong signature" do
      deliver("issues", { action: "opened" }, secret: "wrong")
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects unsigned deliveries" do
      post "/webhooks/github", params: "{}", headers: { "Content-Type" => "application/json", "X-GitHub-Event" => "ping" }
      expect(response).to have_http_status(:unauthorized)
    end

    it "applies an opened issue and updates the boards" do
      perform_enqueued_jobs do
        deliver("issues", { action: "opened", issue: gh_issue(id: 7, labels: %w[bug]), repository: { id: 555 } })
      end
      expect(response).to have_http_status(:accepted)
      expect(repository.issues.sole).to have_attributes(number: 7, labels: %w[bug])
      expect(board.reload.issues_count).to eq(1)
    end

    it "hides deleted and transferred issues" do
      create(:issue, repository:, forge_issue_id: "7")
      perform_enqueued_jobs { deliver("issues", { action: "transferred", issue: { id: 7 }, repository: { id: 555 } }) }
      expect(repository.issues.sole.state).to eq("deleted")
    end

    it "runs a full sync when a label is renamed" do
      deliver("label", { action: "edited", label: { name: "bug" }, repository: { id: 555 } })
      expect(IssueSyncJob).to have_been_enqueued.with(repository.id, full: true)
    end

    it "flags repositories when the app is uninstalled" do
      repository.update!(installation_id: 77)
      deliver("installation", { action: "deleted", installation: { id: 77 }, repositories: [] })
      expect(repository.reload).to have_attributes(installation_id: nil, sync_status: "error")
    end

    it "answers pings" do
      deliver("ping", { zen: "Keep it logically awesome." })
      expect(response).to have_http_status(:accepted)
    end
  end

  describe "GitLab" do
    let(:forge) { create(:forge_instance, :gitlab) }
    let(:identity) { create(:identity, forge_instance: forge, access_token: "gl-tok") }
    let!(:repository) { create(:repository, forge_instance: forge, forge_repo_id: "42", connected_by: identity, webhook_secret: "tok-123") }

    def deliver(payload, token: "tok-123")
      post "/webhooks/gitlab/#{forge.id}", params: payload.to_json,
        headers: { "Content-Type" => "application/json", "X-Gitlab-Token" => token }
    end

    it "rejects a wrong secret token" do
      deliver({ object_kind: "issue", project: { id: 42 }, object_attributes: { iid: 1 } }, token: "nope")
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects deliveries for unknown projects" do
      deliver({ object_kind: "issue", project: { id: 999 } })
      expect(response).to have_http_status(:unauthorized)
    end

    it "fetches and stores the changed issue" do
      stub_request(:get, "https://gitlab.example.org/api/v4/projects/42/issues/5?with_labels_details=true")
        .to_return(status: 200, headers: json_headers, body: gl_issue(id: 500, iid: 5, labels: %w[ux]).to_json)
      perform_enqueued_jobs { deliver({ object_kind: "issue", project: { id: 42 }, object_attributes: { iid: 5 } }) }
      expect(repository.issues.sole).to have_attributes(number: 5, labels: %w[ux])
    end
  end
end
