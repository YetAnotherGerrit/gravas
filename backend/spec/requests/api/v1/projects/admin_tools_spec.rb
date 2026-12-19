require "rails_helper"

RSpec.describe "Admin tools: voter rules, invites, board history, preview, voiding" do
  include ActiveJob::TestHelper

  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository) }
  let!(:issues) { create_list(:issue, 3, repository:) }
  let(:board) { create(:board, project:, algorithm: "elo") }
  let(:project_url) { "/api/v1/projects/#{project.slug}" }
  let(:board_url) { "#{project_url}/boards/#{board.id}" }

  def json = response.parsed_body

  def vote!(winner, loser, voter:, at: Time.current)
    low, high = Vote.ordered_pair(winner.id, loser.id)
    Vote.create!(project:, issue_low_id: low, issue_high_id: high, outcome: winner.id == low ? "low" : "high",
      voter:, matchup_nonce: SecureRandom.hex, created_at: at)
  end

  before do
    project.repositories << repository
    BoardMaterializer.new(board).call
  end

  def login_admin
    login_github(forge).tap { project.memberships.create!(user: it, role: "admin") }
  end

  describe "voter rules" do
    it "are set by project admins and recompute the rankings" do
      login_admin
      Board.update_all(recompute_requested_at: nil)
      patch project_url, params: { project: { voter_policy: { mode: "members", min_account_age_days: "30" } } }, as: :json
      expect(json["project"]["voter_policy"]).to eq("mode" => "members", "min_account_age_days" => 30)
      expect(board.reload.recompute_requested_at).to be_present
      expect(AuditEvent.where(action: "project.voter_policy")).to exist

      patch project_url, params: { project: { voter_policy: { mode: "nobody" } } }, as: :json
      expect(json.dig("error", "fields")).to have_key("voter_policy")
    end

    it "tell voters why they can't vote" do
      project.update!(voter_policy: { "mode" => "invited" })
      login_github(forge, login: "outsider")
      get "#{board_url}/matchup"
      expect(response).to have_http_status(:forbidden)
      expect(json.dig("error", "code")).to eq("not_invited")
      get board_url
      expect(json["board"]).to include("can_vote" => false, "vote_blocked_reason" => "not_invited")
    end
  end

  describe "invites" do
    it "adds and removes people by forge handle" do
      login_admin
      post "#{project_url}/invites", params: { handle: "github.com:Grace" }, as: :json
      expect(response).to have_http_status(:created)
      expect(json["invites"]).to eq([ { "id" => ProjectInvite.sole.id, "handle" => "github.com:grace" } ])

      post "#{project_url}/invites", params: { handle: "gitlab.nowhere:x" }, as: :json
      expect(json.dig("error", "code")).to eq("unknown_forge")

      delete "#{project_url}/invites/#{ProjectInvite.sole.id}"
      expect(json["invites"]).to be_empty
    end

    it "let invited people vote" do
      project.update!(voter_policy: { "mode" => "invited" })
      project.invites.create!(forge_instance: forge, login: "octocat", created_at: Time.current)
      login_github(forge, login: "octocat")
      get "#{board_url}/matchup"
      expect(json["matchup"]).to be_present
    end
  end

  describe "board history" do
    it "records changes and reverts to an earlier version" do
      login_admin
      post "#{project_url}/boards", params: { board: { name: "Bugs", filter: {} } }, as: :json
      url = "#{project_url}/boards/#{json['board']['id']}"
      patch url, params: { board: { algorithm: "glicko2", decay_half_life_days: 30 } }, as: :json
      patch url, params: { board: { name: "Bugs" } }, as: :json # no change: no new version

      get "#{url}/versions"
      expect(json["versions"].map { it["number"] }).to eq([ 2, 1 ])
      expect(json["versions"].first["changed_keys"]).to contain_exactly("algorithm", "decay_half_life_days")
      expect(json["versions"].first["created_by"]).to be_present

      post "#{url}/versions/1/revert"
      expect(json["board"]).to include("algorithm" => "elo", "decay_half_life_days" => nil)
      get "#{url}/versions"
      expect(json["versions"].first).to include("number" => 3, "reverted_from" => 1)
    end
  end

  describe "ranking preview" do
    it "shows rank changes of proposed settings without saving them" do
      login_admin
      a, b, c = issues
      voter = create(:user)
      vote!(c, a, voter:, at: 200.days.ago)
      vote!(c, b, voter:, at: 200.days.ago)
      vote!(a, b, voter: create(:user))
      post "#{board_url}/ranking_preview", params: { board: { filter: { labels: { include: [ "nope" ] } } } }, as: :json
      expect(json).to include("current_count" => 3, "proposed_count" => 0, "removed_count" => 3)

      post "#{board_url}/ranking_preview", params: { board: { decay_half_life_days: 10 } }, as: :json
      expect(json["moved_count"]).to be > 0
      expect(json["changes"].first).to include("issue" => a_hash_including("id"), "from" => Integer, "to" => Integer)
      expect(board.reload.decay_half_life_days).to be_nil

      post "#{board_url}/ranking_preview", params: { board: { algorithm: "elo", algo_params: { k: "999" } } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "voiding votes" do
    it "stops and restores counting a person's votes, keeping newer decisions" do
      login_admin
      a, b, c = issues
      voter = create(:user)
      vote!(a, b, voter:)
      vote!(a, c, voter:)
      post "#{project_url}/weights/voters/#{voter.id}/void", params: { reason: "bot" }, as: :json
      expect(Vote.active.where(voter:)).to be_empty
      expect(Vote.where(voter:).pluck(:void_reason).uniq).to eq([ "bot" ])
      expect(json["voters"].sole).to include("voided" => 2, "eligible" => true)

      vote!(b, a, voter:) # decided again after voiding
      post "#{project_url}/weights/voters/#{voter.id}/restore"
      active = Vote.active.where(voter:)
      expect(active.count).to eq(2)
      expect(active.find_by(issue_low_id: [ a.id, b.id ].min, issue_high_id: [ a.id, b.id ].max).voided_at).to be_nil
      expect(AuditEvent.where(action: %w[project.votes_voided project.votes_restored]).count).to eq(2)
    end

    it "flags unusually fast voting" do
      login_admin
      voter = create(:user)
      create_list(:issue, 13, repository:) # 16 issues: 120 pairs
      Issue.all.to_a.combination(2).each_with_index do |(x, y), i|
        vote!(x, y, voter:, at: 1.hour.ago.beginning_of_hour + (i * 20).seconds)
      end
      get "#{project_url}/weights"
      expect(json["voters"].sole).to include("peak_hour" => 120, "votes_24h" => 120, "unusual" => true)
    end
  end
end
