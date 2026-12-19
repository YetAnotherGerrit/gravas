require "rails_helper"

RSpec.describe "Ranking replay and snapshots" do
  include ActiveJob::TestHelper

  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository) }
  let(:board) { create(:board, project:, algorithm: "elo") }
  let(:issues) { create_list(:issue, 3, repository:) }
  let(:alice) { create(:user) }
  let(:bob) { create(:user) }

  before do
    project.repositories << repository
    issues
    BoardMaterializer.new(board).call
    clear_enqueued_jobs
    Board.update_all(recompute_requested_at: nil)
  end

  def vote!(winner, loser, voter: alice, at: Time.current, outcome: nil)
    low, high = Vote.ordered_pair(winner.id, loser.id)
    outcome ||= winner.id == low ? "low" : "high"
    Vote.create!(project:, criterion_key: board.criterion_key, issue_low_id: low, issue_high_id: high, outcome:,
      voter:, matchup_nonce: SecureRandom.hex, created_at: at)
  end

  def replay(now: Time.current) = Ranking::Replay.new(board.reload, now:).call
  def score(result, issue) = result.ratings.find { it[:issue_id] == issue.id }[:score]

  it "ranks the winner first and counts matches" do
    a, b, c = issues
    vote!(a, b)
    vote!(a, c)
    result = replay
    expect(result.ratings.first).to include(issue_id: a.id, rank: 1, matches: 2)
    expect(result.votes_count).to eq(2)
    expect(result.confidence).to be_between(0, 1).exclusive
  end

  it "applies role weights and overrides; weight 0 ignores a voter" do
    a, b = issues
    vote!(a, b, voter: alice)
    vote!(b, a, voter: bob)
    expect(score(replay, a)).to be_within(5).of(score(replay, b)) # Elo: order matters a little

    RepositoryPermission.create!(repository:, user: alice, role: "admin", synced_at: Time.current)
    project.update!(role_weights: { "admin" => 3 })
    expect(score(replay, a)).to be > score(replay, b)

    project.weight_overrides.create!(user: alice, weight: 0)
    result = replay
    expect(result.votes_count).to eq(1)
    expect(score(result, b)).to be > score(result, a)
  end

  it "lets old votes fade with the half-life" do
    a, b = issues
    vote!(a, b, at: 300.days.ago)
    vote!(b, a, voter: bob, at: 1.day.ago)
    expect(score(replay, a)).to be_within(5).of(score(replay, b))
    board.update!(decay_half_life_days: 30)
    expect(score(replay, b)).to be > score(replay, a) + 10
  end

  it "ignores votes on issues that left the board" do
    a, b, c = issues
    vote!(a, c)
    BoardExclusion.create!(board:, issue: c)
    BoardMaterializer.new(board).call
    expect(replay.votes_count).to eq(0)
    expect(replay.ratings.map { it[:issue_id] }).to contain_exactly(a.id, b.id)
  end

  it "is deterministic" do
    a, b, c = issues
    vote!(a, b, at: 2.days.ago)
    vote!(c, a, at: 1.day.ago)
    now = Time.current
    expect(replay(now:)).to eq(replay(now:))
  end

  describe "recompute requests" do
    it "coalesce: one job per burst, re-armed once the job starts" do
      expect(Board.request_recompute(board.id)).to eq([ board.id ])
      expect(Board.request_recompute(board.id)).to eq([])
      expect(enqueued_jobs.count { it["job_class"] == "RecomputeBoardJob" }).to eq(1)

      perform_enqueued_jobs(only: RecomputeBoardJob)
      expect(board.reload.recompute_requested_at).to be_nil
      expect(board.live_snapshot).to be_present
      expect(Board.request_recompute(board.id)).to eq([ board.id ])
    end

    it "swap the live snapshot and drop the old one" do
      RecomputeBoardJob.perform_now(board.id)
      first = board.reload.live_snapshot_id
      vote!(*issues.first(2))
      RecomputeBoardJob.perform_now(board.id)
      expect(board.reload.live_snapshot_id).not_to eq(first)
      expect(RatingSnapshot.where(board:).count).to eq(1)
      expect(board.live_snapshot.ratings.count).to eq(3)
      expect(board.live_snapshot.votes_count).to eq(1)
    end

    it "are triggered by votes for every board sharing the criterion" do
      twin = create(:board, project:, criterion_key: board.criterion_key)
      Board.update_all(recompute_requested_at: nil)
      clear_enqueued_jobs
      get_token = Matchmaking::Matchmaker.new(board, alice).call.pair
      token = Matchmaking::Token.issue(board:, user: alice, left_id: get_token[0], right_id: get_token[1])
      VoteRecorder.new(board, alice, token).vote!("left")
      expect(Board.where.not(recompute_requested_at: nil).pluck(:id)).to contain_exactly(board.id, twin.id)
    end
  end
end
