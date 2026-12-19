require "rails_helper"

RSpec.describe "Voting API" do
  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository, private: false) }
  let(:board) { create(:board, project:, coverage_k: 1) }
  let!(:issues) { create_list(:issue, 3, repository:) }
  let(:base) { "/api/v1/projects/#{project.slug}/boards/#{board.id}/matchup" }

  def json = response.parsed_body

  before do
    project.repositories << repository
    BoardMaterializer.new(board).call
  end

  it "requires login" do
    get base
    expect(response).to have_http_status(:unauthorized)
  end

  it "runs the voting loop: matchup, vote, next matchup, done" do
    user = login_github(forge)
    get base
    expect(response).to have_http_status(:ok)
    matchup = json["matchup"]
    expect(matchup["left"]).to include("title", "body_html")
    expect(json["progress"]).to include("issues" => 3, "k" => 1, "percent" => 0)

    post "#{base}/vote", params: { token: matchup["token"], choice: "left" }
    expect(response).to have_http_status(:created)
    vote = Vote.sole
    winner = vote.outcome == "low" ? vote.issue_low_id : vote.issue_high_id
    expect(winner).to eq(matchup["left"]["id"])
    expect(vote).to have_attributes(voter: user, origin_board: board, project:)

    post "#{base}/vote", params: { token: json["matchup"]["token"], choice: "tie" }
    expect(Vote.last.outcome).to eq("tie")
    expect(json["matchup"]).to be_nil
    expect(json["progress"]["percent"]).to eq(100)
  end

  it "rejects a reused token" do
    login_github(forge)
    get base
    token = json["matchup"]["token"]
    post "#{base}/vote", params: { token:, choice: "right" }
    post "#{base}/vote", params: { token:, choice: "left" }
    expect(response).to have_http_status(:conflict)
    expect(json.dig("error", "code")).to eq("matchup_used")
    expect(Vote.count).to eq(1)
  end

  it "rejects tampered, expired and foreign tokens and bad choices" do
    login_github(forge)
    get base
    token = json["matchup"]["token"]
    post "#{base}/vote", params: { token: "#{token}x", choice: "left" }
    expect(json.dig("error", "code")).to eq("invalid_matchup")
    post "#{base}/vote", params: { token:, choice: "both" }
    expect(json.dig("error", "code")).to eq("invalid_choice")

    other = create(:board, project:)
    BoardMaterializer.new(other).call
    post "/api/v1/projects/#{project.slug}/boards/#{other.id}/matchup/vote", params: { token:, choice: "left" }
    expect(json.dig("error", "code")).to eq("invalid_matchup")

    travel 31.minutes do
      post "#{base}/vote", params: { token:, choice: "left" }
      expect(json.dig("error", "code")).to eq("invalid_matchup")
    end
    expect(Vote.count).to eq(0)
  end

  it "supersedes the earlier vote when the same pair is voted again" do
    login_github(forge)
    project.update!(revote_after_days: 1)
    get base
    pair = [ json["matchup"]["left"]["id"], json["matchup"]["right"]["id"] ]
    post "#{base}/vote", params: { token: json["matchup"]["token"], choice: "left" }

    travel 2.days do
      token = nil
      10.times do
        get base
        token = json["matchup"]["token"] if [ json["matchup"]["left"]["id"], json["matchup"]["right"]["id"] ].sort == pair.sort
        break if token

        post "#{base}/skip", params: { token: json["matchup"]["token"] }
      end
      post "#{base}/vote", params: { token:, choice: "tie" }
    end
    expect(Vote.count).to eq(2)
    expect(Vote.active.sole.outcome).to eq("tie")
    expect(Vote.where.not(superseded_at: nil).count).to eq(1)
  end

  it "skips a pair without voting" do
    user = login_github(forge)
    get base
    post "#{base}/skip", params: { token: json["matchup"]["token"] }
    expect(response).to have_http_status(:ok)
    expect(Vote.count).to eq(0)
    expect(Skip.sole).to have_attributes(voter: user, project:)
  end

  it "hides a pair skipped on one board on the other boards of the project" do
    login_github(forge)
    other = create(:board, project:, coverage_k: 1)
    BoardMaterializer.new(other).call
    get base
    skipped = [ json["matchup"]["left"]["id"], json["matchup"]["right"]["id"] ].sort
    post "#{base}/skip", params: { token: json["matchup"]["token"] }
    5.times do
      get "/api/v1/projects/#{project.slug}/boards/#{other.id}/matchup"
      pair = [ json["matchup"]["left"]["id"], json["matchup"]["right"]["id"] ].sort
      expect(pair).not_to eq(skipped)
    end
  end

  it "rejects votes for issues that left the board" do
    login_github(forge)
    get base
    BoardExclusion.create!(board:, issue_id: json["matchup"]["left"]["id"])
    BoardMaterializer.new(board).call
    post "#{base}/vote", params: { token: json["matchup"]["token"], choice: "left" }
    expect(json.dig("error", "code")).to eq("issue_left_board")
  end

  describe "boards with private repositories" do
    before { repository.update!(private: true) }

    it "are hidden from non-admins" do
      login_github(forge)
      get base
      expect(response).to have_http_status(:not_found)
      get "/api/v1/projects/#{project.slug}/boards"
      expect(json["boards"]).to be_empty
      get "/api/v1/projects/#{project.slug}/boards/#{board.id}"
      expect(response).to have_http_status(:not_found)
    end

    it "are shown to project admins" do
      user = login_github(forge)
      project.memberships.create!(user:, role: "admin")
      get base
      expect(json["matchup"]).to be_present
      get "/api/v1/projects/#{project.slug}/boards"
      expect(json["boards"].sole).to include("can_vote" => true)
    end
  end

  it "keeps the filter facets for project admins" do
    login_github(forge)
    get "/api/v1/projects/#{project.slug}/facets"
    expect(response).to have_http_status(:forbidden)
  end
end
