require "rails_helper"

RSpec.describe "Projects API" do
  include ActiveJob::TestHelper

  let(:forge) { github_forge }

  def json = response.parsed_body

  describe "projects" do
    it "requires login" do
      get "/api/v1/projects"
      expect(response).to have_http_status(:unauthorized)
    end

    it "lets only instance admins create projects" do
      login_github(forge)
      post "/api/v1/projects", params: { project: { name: "Acme Core" } }
      expect(response).to have_http_status(:forbidden)
    end

    it "creates a project and makes the creator its admin" do
      user = login_github(forge)
      user.update!(instance_admin: true)
      post "/api/v1/projects", params: { project: { name: "Acme Core", description: "Main backlog" } }
      expect(response).to have_http_status(:created)
      expect(json["project"]).to include("slug" => "acme-core", "can_admin" => true)
      expect(Project.sole.admin?(user)).to be(true)

      get "/api/v1/projects"
      expect(json["projects"].map { it["slug"] }).to eq([ "acme-core" ])
    end

    it "lists all projects only to instance admins, others see the ones they take part in" do
      user = login_github(forge)
      admin_of, voted_in, skipped_in = create_list(:project, 3)
      create(:project, name: "Elsewhere")
      admin_of.memberships.create!(user:, role: "admin")
      repository = create(:repository)
      a, b = create_list(:issue, 2, repository:)
      Vote.create!(project: voted_in, issue_low_id: a.id, issue_high_id: b.id, outcome: "tie", voter: user,
        matchup_nonce: "n", created_at: Time.current)
      Skip.create!(project: skipped_in, issue_low_id: a.id, issue_high_id: b.id, voter: user)

      get "/api/v1/projects"
      expect(json["projects"].map { it["slug"] }).to match_array([ admin_of, voted_in, skipped_in ].map(&:slug))

      user.update!(instance_admin: true)
      get "/api/v1/projects"
      expect(json["projects"].size).to eq(4)

      get "/api/v1/projects", params: { mine: 1 }
      expect(json["projects"].size).to eq(3)
    end

    it "shows the landing page without login, with boards whose ranking is public" do
      project = create(:project, description: "Our backlog")
      project.repositories << create(:repository, forge_instance: forge, private: false) <<
        create(:repository, forge_instance: forge, private: true)
      create(:board, project:, name: "Open", visibility: "public")
      create(:board, project:, name: "Voters", visibility: "voters")
      get "/api/v1/projects/#{project.slug}"
      expect(json["project"]).to include("name" => project.name, "description" => "Our backlog", "can_admin" => false)
      expect(json["project"]["boards"].map { it["name"] }).to eq([ "Open" ])
      expect(json["project"]).to include("boards_count" => 1, "repositories_count" => 1)

      login_github(forge)
      get "/api/v1/projects/#{project.slug}"
      expect(json["project"]["boards"].map { it["name"] }).to eq(%w[Open Voters])
    end

    it "validates slugs" do
      login_github(forge).update!(instance_admin: true)
      post "/api/v1/projects", params: { project: { name: "X", slug: "Not valid!" } }
      expect(json.dig("error", "fields")).to have_key("slug")
    end

    it "stores the project's revote interval" do
      user = login_github(forge)
      project = create(:project)
      project.memberships.create!(user:, role: "admin")
      patch "/api/v1/projects/#{project.slug}", params: { project: { revote_after_days: "30" } }
      expect(json["project"]).to include("revote_after_days" => 30)
      patch "/api/v1/projects/#{project.slug}", params: { project: { revote_after_days: "0" } }
      expect(json.dig("error", "fields")).to have_key("revote_after_days")
    end

    it "lets only project admins change or delete it" do
      project = create(:project)
      login_github(forge)
      patch "/api/v1/projects/#{project.slug}", params: { project: { name: "Hijacked" } }
      expect(response).to have_http_status(:forbidden)
      delete "/api/v1/projects/#{project.slug}"
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "repositories" do
    let!(:user) { login_github(forge) }
    let(:project) { create(:project).tap { it.memberships.create!(user:, role: "admin") } }

    def stub_repo(admin:)
      stub_request(:get, "https://api.github.com/repos/acme/app")
        .to_return(status: 200, headers: json_headers, body: { id: 555, full_name: "acme/app",
          html_url: "https://github.com/acme/app", private: false, permissions: { admin: } }.to_json)
    end

    it "connects a repository the user administers and syncs it" do
      stub_repo(admin: true)
      stub_request(:get, "https://api.github.com/repos/acme/app/installation").to_return(status: 200, headers: json_headers, body: { id: 77 }.to_json)

      post "/api/v1/projects/#{project.slug}/repositories", params: { forge_instance_id: forge.id, full_path: "acme/app" }

      expect(response).to have_http_status(:created)
      expect(json["repository"]).to include("full_path" => "acme/app", "sync_status" => "pending")
      expect(Repository.sole).to have_attributes(installation_id: 77, forge_repo_id: "555")
      expect(IssueSyncJob).to have_been_enqueued.with(Repository.sole.id, full: true)
    end

    it "refuses repositories without admin rights" do
      stub_repo(admin: false)
      post "/api/v1/projects/#{project.slug}/repositories", params: { forge_instance_id: forge.id, full_path: "acme/app" }
      expect(json.dig("error", "code")).to eq("not_repo_admin")
      expect(Repository.count).to eq(0)
    end

    it "explains a missing app installation" do
      stub_repo(admin: true)
      stub_request(:get, "https://api.github.com/repos/acme/app/installation").to_return(status: 404, body: "")
      post "/api/v1/projects/#{project.slug}/repositories", params: { forge_instance_id: forge.id, full_path: "acme/app" }
      expect(json.dig("error", "code")).to eq("app_not_installed")
    end

    it "requires an identity on that forge" do
      gitlab = create(:forge_instance, :gitlab)
      post "/api/v1/projects/#{project.slug}/repositories", params: { forge_instance_id: gitlab.id, full_path: "g/p" }
      expect(json.dig("error", "code")).to eq("no_identity")
    end

    it "removes a repository and drops its cache when no project uses it" do
      repo = create(:repository, forge_instance: forge)
      project.project_repositories.create!(repository: repo)
      create(:issue, repository: repo)
      delete "/api/v1/projects/#{project.slug}/repositories/#{repo.id}"
      expect(response).to have_http_status(:no_content)
      expect(Repository.count).to eq(0)
      expect(Issue.count).to eq(0)
    end

    it "keeps a repository another project still uses" do
      repo = create(:repository, forge_instance: forge)
      project.project_repositories.create!(repository: repo)
      create(:project).project_repositories.create!(repository: repo)
      delete "/api/v1/projects/#{project.slug}/repositories/#{repo.id}"
      expect(Repository.count).to eq(1)
    end

    it "is closed to non-admins" do
      other = create(:project)
      post "/api/v1/projects/#{other.slug}/repositories", params: { forge_instance_id: forge.id, full_path: "acme/app" }
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "boards" do
    let!(:user) { login_github(forge) }
    let(:project) { create(:project).tap { it.memberships.create!(user:, role: "admin") } }
    let(:repo) { create(:repository, forge_instance: forge) }
    let!(:bug) { create(:issue, repository: repo, labels: %w[bug], label_colors: { "bug" => "#d73a4a" }, milestone: "v1") }
    let!(:feature) { create(:issue, repository: repo, labels: %w[feature], assignees: %w[alice]) }

    before { project.project_repositories.create!(repository: repo) }

    it "creates a board, materializes it and lists its issues" do
      post "/api/v1/projects/#{project.slug}/boards", params: {
        board: { name: "Bugs", filter: { labels: { include: [ "bug" ] } } }
      }
      expect(response).to have_http_status(:created)
      expect(json["board"]).to include("name" => "Bugs", "issues_count" => 1)

      get "/api/v1/projects/#{project.slug}/boards/#{json.dig('board', 'id')}/issues"
      expect(json["issues"].map { it["id"] }).to eq([ bug.id ])
      expect(json.dig("issues", 0, "labels")).to eq([ { "name" => "bug", "color" => "#d73a4a" } ])
    end

    it "re-materializes when the filter changes" do
      board = create(:board, project:)
      BoardMaterializer.new(board).call
      patch "/api/v1/projects/#{project.slug}/boards/#{board.id}", params: { board: { filter: { assignees: [ "alice" ] } } }
      expect(json["board"]["issues_count"]).to eq(1)
      expect(board.reload.issues).to eq([ feature ])
    end

    it "previews a filter without saving" do
      post "/api/v1/projects/#{project.slug}/boards/preview", params: { filter: { milestones: [ "v1" ] } }
      expect(json["count"]).to eq(1)
      expect(json.dig("sample", 0, "title")).to eq(bug.title)
    end

    it "excludes and re-includes issues" do
      board = create(:board, project:)
      BoardMaterializer.new(board).call
      post "/api/v1/projects/#{project.slug}/boards/#{board.id}/exclusions", params: { issue_id: bug.id, reason: "duplicate" }
      expect(json["board"]).to include("issues_count" => 1, "exclusions_count" => 1)

      get "/api/v1/projects/#{project.slug}/boards/#{board.id}/issues", params: { excluded: 1 }
      expect(json["issues"].map { it["id"] }).to eq([ bug.id ])

      delete "/api/v1/projects/#{project.slug}/boards/#{board.id}/exclusions/#{bug.id}"
      expect(json["board"]).to include("issues_count" => 2, "exclusions_count" => 0)
    end

    it "lists facets for the filter builder" do
      get "/api/v1/projects/#{project.slug}/facets"
      expect(json["labels"]).to include({ "name" => "bug", "color" => "#d73a4a", "count" => 1 })
      expect(json["milestones"]).to eq([ { "name" => "v1", "count" => 1 } ])
      expect(json["assignees"]).to eq([ { "name" => "alice", "count" => 1 } ])
    end

    it "lets other users read boards but not change them" do
      board = create(:board, project:)
      delete "/api/v1/session"
      login_github(forge, id: 202, login: "other")
      get "/api/v1/projects/#{project.slug}/boards/#{board.id}"
      expect(response).to have_http_status(:ok)
      patch "/api/v1/projects/#{project.slug}/boards/#{board.id}", params: { board: { name: "x" } }
      expect(response).to have_http_status(:forbidden)
    end

    it "rejects invalid filters" do
      post "/api/v1/projects/#{project.slug}/boards", params: { board: { name: "X", filter: { states: [ "merged" ] } } }
      expect(json.dig("error", "fields")).to have_key("filter")
    end
  end

  describe "project admins" do
    let!(:user) { login_github(forge) }
    let(:project) { create(:project).tap { it.memberships.create!(user:, role: "admin") } }

    it "adds an admin by forge handle and keeps at least one" do
      other = create(:identity, forge_instance: forge, login: "Hubot").user
      post "/api/v1/projects/#{project.slug}/admins", params: { handle: "github.com:hubot" }
      expect(json["admins"].map { it["id"] }).to contain_exactly(user.id, other.id)

      delete "/api/v1/projects/#{project.slug}/admins/#{other.id}"
      expect(response).to have_http_status(:no_content)
      delete "/api/v1/projects/#{project.slug}/admins/#{user.id}"
      expect(json.dig("error", "code")).to eq("last_admin")
    end
  end
end
