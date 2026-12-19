require "rails_helper"

RSpec.describe "Rankings, visibility and weights API" do
  include ActiveJob::TestHelper

  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository, private: false) }
  let(:board) { create(:board, project:, visibility: "public") }
  let!(:issues) { create_list(:issue, 3, repository:) }
  let(:url) { "/api/v1/projects/#{project.slug}/boards/#{board.id}/ranking" }

  def json = response.parsed_body

  before do
    project.repositories << repository
    BoardMaterializer.new(board).call
    a, b = issues
    Vote.create!(project:, issue_low_id: a.id, issue_high_id: b.id,
      outcome: "high", voter: create(:user), matchup_nonce: "n", created_at: Time.current)
    RecomputeBoardJob.perform_now(board.id)
  end

  describe "ranking" do
    it "is readable without login for public boards, and cacheable" do
      get url
      expect(response).to have_http_status(:ok)
      expect(response.headers["Cache-Control"]).to include("public")
      expect(json["ranking"].first).to include("rank" => 1, "matches" => 1)
      expect(json["ranking"].first["issue"]["id"]).to eq(issues[1].id)
      expect(json["snapshot"]).to include("votes_count" => 1, "algorithm" => "elo")
    end

    it "lists issues added since the last computation after the ranked ones" do
      added = create(:issue, repository:, title: "Brand new")
      BoardMaterializer.new(board).call
      get url
      expect(json["total"]).to eq(4)
      expect(json["ranking"].map { it["rank"] }).to eq([ 1, 2, 3, nil ])
      expect(json["ranking"].last).to include("score" => nil, "matches" => 0)
      expect(json["ranking"].last["issue"]["id"]).to eq(added.id)

      get url, params: { q: "brand" }
      expect(json["ranking"].map { it["issue"]["id"] }).to eq([ added.id ])
    end

    it "asks for login on voter-only boards and hides admin-only ones" do
      board.update!(visibility: "voters")
      get url
      expect(response).to have_http_status(:unauthorized)
      login_github(forge)
      get url
      expect(response).to have_http_status(:ok)
      board.update!(visibility: "admins")
      get url
      expect(response).to have_http_status(:not_found)
    end

    it "never makes rankings with private issues public" do
      repository.update!(private: true)
      get url
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "boards with private issues" do
    before { repository.update!(private: true) }

    it "are visible to users with read access at the forge" do
      user = login_github(forge)
      get "/api/v1/projects/#{project.slug}/boards"
      expect(json["boards"]).to be_empty
      RepositoryPermission.create!(repository:, user:, role: "read", synced_at: Time.current)
      get "/api/v1/projects/#{project.slug}/boards"
      expect(json["boards"].sole).to include("can_vote" => true, "can_view_ranking" => true)
      RepositoryPermission.sole.update!(role: "none")
      get "/api/v1/projects/#{project.slug}/boards/#{board.id}/matchup"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "board settings" do
    it "validates algorithm parameters and recomputes on change" do
      user = login_github(forge)
      project.memberships.create!(user:, role: "admin")
      Board.update_all(recompute_requested_at: nil)
      patch "/api/v1/projects/#{project.slug}/boards/#{board.id}",
        params: { board: { algorithm: "glicko2", algo_params: { tau: "9" } } }, as: :json
      expect(json.dig("error", "fields", "algo_params")).to be_present

      patch "/api/v1/projects/#{project.slug}/boards/#{board.id}",
        params: { board: { algorithm: "bradley_terry", algo_params: { prior: "2" }, decay_half_life_days: 90 } }, as: :json
      expect(json["board"]).to include("algorithm" => "bradley_terry", "algo_params" => { "prior" => 2.0 },
        "decay_half_life_days" => 90)
      expect(board.reload.recompute_requested_at).to be_present
    end
  end

  describe "weights" do
    let(:weights_url) { "/api/v1/projects/#{project.slug}/weights" }

    it "is for project admins only" do
      login_github(forge)
      get weights_url
      expect(response).to have_http_status(:forbidden)
    end

    it "sets role weights and per-voter overrides" do
      user = login_github(forge)
      project.memberships.create!(user:, role: "admin")
      voter = Vote.sole.voter
      get weights_url
      expect(json["voters"].sole).to include("id" => voter.id, "role" => "none", "votes" => 1, "weight" => 1.0)

      patch weights_url, params: { role_weights: { admin: "3", none: "0.5" } }, as: :json
      expect(json["role_weights"]).to include("admin" => 3.0, "none" => 0.5, "write" => 1.0)
      expect(json["voters"].sole["weight"]).to eq(0.5)

      put "#{weights_url}/voters/#{voter.id}", params: { weight: "2" }, as: :json
      expect(json["voters"].sole).to include("override" => 2.0, "weight" => 2.0)
      put "#{weights_url}/voters/#{voter.id}", params: { weight: "" }, as: :json
      expect(json["voters"].sole).to include("override" => nil, "weight" => 0.5)

      patch weights_url, params: { role_weights: { admin: "-1" } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
