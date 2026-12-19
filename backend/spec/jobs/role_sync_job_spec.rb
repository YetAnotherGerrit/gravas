require "rails_helper"

RSpec.describe RoleSyncJob do
  include ActiveJob::TestHelper

  let!(:forge) { github_forge }
  let(:user) { create(:user) }
  let!(:identity) { create(:identity, user:, forge_instance: forge, login: "octocat") }
  let(:repository) { create(:repository, private: true) }
  let(:project) { create(:project) }

  before do
    project.repositories << repository
    stub_installation_token
  end

  def stub_permission(body: nil, status: 200)
    stub_request(:get, "https://api.github.com/repositories/#{repository.forge_repo_id}/collaborators/octocat/permission")
      .to_return(status:, headers: json_headers, body: (body || {}).to_json)
  end

  it "stores the GitHub role and asks for a recompute when it changed" do
    board = create(:board, project:)
    Board.update_all(recompute_requested_at: nil)
    stub_permission(body: { permission: "write", role_name: "maintain" })
    described_class.perform_now(user.id)
    expect(RepositoryPermission.sole).to have_attributes(user:, repository:, role: "maintain")
    expect(user.reload.roles_synced_at).to be_present
    expect(board.reload.recompute_requested_at).to be_present
  end

  it "treats an unknown user as having no access" do
    stub_permission(status: 404, body: { message: "Not Found" })
    described_class.perform_now(user.id)
    expect(RepositoryPermission.sole.role).to eq("none")
  end

  it "keeps the previous role when the forge fails" do
    RepositoryPermission.create!(repository:, user:, role: "read", synced_at: 1.day.ago)
    stub_permission(status: 500)
    described_class.perform_now(user.id)
    expect(RepositoryPermission.sole.role).to eq("read")
  end

  it "maps GitLab access levels" do
    gitlab = create(:forge_instance, kind: "gitlab", base_url: "https://gitlab.example.org", client_id: "x", client_secret: "y")
    gl_identity = create(:identity, user:, forge_instance: gitlab, forge_uid: "7", access_token: "gl_token")
    gl_repo = Repository.create!(forge_instance: gitlab, forge_repo_id: "99", full_path: "g/p", html_url: "https://gitlab.example.org/g/p",
      private: true, connected_by: gl_identity)
    project.repositories << gl_repo
    stub_permission(body: { permission: "read" })
    stub_request(:get, "https://gitlab.example.org/api/v4/projects/99/members/all/7")
      .to_return(headers: json_headers, body: { access_level: 30 }.to_json)
    described_class.perform_now(user.id)
    expect(RepositoryPermission.find_by(repository: gl_repo).role).to eq("write")
  end
end
