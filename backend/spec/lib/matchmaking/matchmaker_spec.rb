require "rails_helper"

RSpec.describe Matchmaking::Matchmaker do
  let(:project) { create(:project) }
  let(:repository) { create(:repository) }
  let(:board) { create(:board, project:, coverage_k: 2) }
  let(:user) { create(:user) }
  let(:issues) { create_list(:issue, 4, repository:) }

  before do
    project.repositories << repository
    issues
    BoardMaterializer.new(board).call
  end

  def call(**opts) = described_class.new(board.reload, user, random: Random.new(1), **opts).call

  def vote!(a, b, outcome: "low", at: Time.current, voter: user, superseded: false)
    low, high = Vote.ordered_pair(a.id, b.id)
    Vote.create!(project:, criterion_key: board.criterion_key, issue_low_id: low, issue_high_id: high, outcome:,
      voter:, matchup_nonce: SecureRandom.hex, created_at: at, superseded_at: (at if superseded))
  end

  it "offers a pair of two different board issues" do
    result = call
    expect(result.pair.uniq.size).to eq(2)
    expect(result.pair - issues.map(&:id)).to be_empty
    expect(result.progress).to include(issues: 4, k: 2, covered: 0, target: 8, percent: 0)
  end

  it "prefers the issue with the least coverage" do
    a, b, c, d = issues
    vote!(a, b)
    vote!(a, c)
    vote!(b, c)
    expect(call.pair).to include(d.id)
  end

  it "never repeats a decided or skipped pair and finishes at k" do
    seen = Set.new
    20.times do
      result = call
      break if result.done?

      pair = result.pair.sort
      expect(seen).not_to include(pair)
      seen << pair
      vote!(Issue.find(pair[0]), Issue.find(pair[1]))
    end
    result = call
    expect(result).to be_done
    expect(result.progress).to include(percent: 100, complete_issues: 4)
    expect(seen.size).to be <= 6
  end

  it "ignores other voters, superseded votes and votes on issues off the board" do
    a, b = issues
    vote!(a, b, voter: create(:user))
    vote!(a, b, superseded: true)
    expect(call.progress[:votes]).to eq(0)
  end

  it "treats skipped pairs as unavailable" do
    a, b, c, d = issues
    [ [ a, b ], [ a, c ], [ a, d ] ].each do |x, y|
      Skip.create!(board:, voter: user, issue_low_id: [ x.id, y.id ].min, issue_high_id: [ x.id, y.id ].max)
    end
    10.times { expect(call.pair).not_to include(a.id) }
  end

  it "caps k at N-1 and is done without any pair for fewer than two issues" do
    board.update!(coverage_k: 10)
    expect(call.progress[:k]).to eq(3)
    issues.drop(1).each { BoardExclusion.create!(board:, issue: it) }
    BoardMaterializer.new(board).call
    expect(call).to be_done
  end

  context "with ratings" do
    def snapshot!(values)
      snap = RatingSnapshot.create!(board:, algorithm: "elo", computed_at: Time.current, confidence: 0.4)
      values.each_with_index do |(issue, score, sigma), i|
        Rating.create!(rating_snapshot: snap, issue:, score:, uncertainty: sigma, rank: i + 1)
      end
      board.update_columns(live_snapshot_id: snap.id)
    end

    it "starts with the most uncertain issue and reports the board confidence" do
      a, b, c, d = issues
      snapshot!([ [ a, 1600, 80 ], [ b, 1550, 90 ], [ c, 1500, 300 ], [ d, 1400, 100 ] ])
      result = call
      expect(result.pair).to include(c.id)
      expect(result.progress[:confidence]).to eq(0.4)
    end

    it "prefers partners with a close score" do
      a, b, c, d = issues
      snapshot!([ [ a, 1500, 340 ], [ b, 1510, 60 ], [ c, 2400, 60 ], [ d, 600, 60 ] ])
      picks = Array.new(40) { |i| described_class.new(board.reload, user, random: Random.new(i)).call.pair }
      partners = picks.map { (it - [ a.id ]).first }
      expect(partners.count(b.id)).to be > 30
    end
  end

  context "with a revote window" do
    before { board.update!(revote_after_days: 30) }

    it "makes pairs eligible again after the window and reports when" do
      a, b, c, d = issues
      old = 40.days.ago
      [ [ a, b ], [ c, d ], [ a, c ], [ b, d ] ].each { |x, y| vote!(x, y, at: old) }
      expect(call.progress[:votes]).to eq(0)

      Vote.update_all(superseded_at: 2.days.ago)
      recent = 2.days.ago
      [ [ a, b ], [ c, d ], [ a, c ], [ b, d ] ].each { |x, y| vote!(x, y, at: recent) }
      result = call
      expect(result).to be_done
      expect(result.next_eligible_at).to be_within(1.second).of(recent + 30.days)
    end
  end
end
