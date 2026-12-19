require "rails_helper"

RSpec.describe "Boards across projects" do
  let!(:forge) { github_forge }
  let(:public_repo) { create(:repository, private: false) }
  let(:private_repo) { create(:repository, private: true) }

  def json = response.parsed_body

  def board_with(repository, name:, issues: 3, project: create(:project))
    project.repositories << repository unless project.repositories.include?(repository)
    create_list(:issue, issues, repository:)
    board = create(:board, project:, name:)
    BoardMaterializer.new(board).call
    board
  end

  it "requires login: without it, projects are reached through their own address" do
    board_with(public_repo, name: "Open").update!(visibility: "public")
    get "/api/v1/boards"
    expect(response).to have_http_status(:unauthorized)
  end

  it "lists visible boards of the user's projects with progress, unfinished first" do
    user = login_github(forge)
    mine = create(:project)
    mine.memberships.create!(user:, role: "admin")
    voted = create(:project)
    fresh = board_with(public_repo, name: "Fresh", project: mine)
    started = board_with(create(:repository), name: "Started", project: voted)
    board_with(private_repo, name: "Secret")
    small = create(:project).tap { it.memberships.create!(user:, role: "admin") }
    empty = board_with(create(:repository), name: "Empty", issues: 1, project: small)
    board_with(create(:repository), name: "Someone else's").update!(visibility: "public")

    a, b = started.issues.order(:id).first(2)
    Vote.create!(project: started.project, issue_low_id: a.id,
      issue_high_id: b.id, outcome: "tie", voter: user, matchup_nonce: "n1", created_at: Time.current)

    get "/api/v1/boards"
    expect(json["boards"].map { [ it["name"], it["status"] ] }).to eq(
      [ [ "Started", "in_progress" ], [ "Fresh", "not_started" ], [ "Empty", "empty" ] ]
    )
    first = json["boards"].first
    expect(first["project"]).to eq("slug" => started.project.slug, "name" => started.project.name)
    expect(first["progress"]).to include("votes" => 1, "issues" => 3)
    expect([ fresh, empty ].map(&:id)).to all(be_in(json["boards"].map { it["id"] }))
  end

  it "shows boards with private issues to the project's admins" do
    user = login_github(forge)
    secret = board_with(private_repo, name: "Secret")
    secret.project.memberships.create!(user:, role: "admin")
    get "/api/v1/boards"
    expect(json["boards"].map { it["name"] }).to eq([ "Secret" ])
  end
end
