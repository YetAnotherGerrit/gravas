require "rails_helper"

RSpec.describe Ranking do
  let(:t0) { Time.utc(2026, 1, 1) }

  def match(low, high, outcome, weight: 1.0, at: t0)
    Ranking::Match.new(low:, high:, outcome:, weight:, at:)
  end

  def params(name, **overrides) = Ranking.params_for(name, overrides.transform_keys(&:to_s))

  # 4 issues with true order 1 > 2 > 3 > 4: every pair played several times,
  # the stronger side winning most but not all games, in shuffled order.
  def synthetic_matches
    pairs = [ [ 1, 2 ], [ 1, 3 ], [ 1, 4 ], [ 2, 3 ], [ 2, 4 ], [ 3, 4 ] ]
    list = pairs.flat_map do |a, b|
      wins = 3 + (b - a) # bigger gap, more lopsided
      Array.new(wins) { match(a, b, 1.0) } + [ match(a, b, 0.0) ]
    end
    list.shuffle(random: Random.new(7)).each_with_index.map { |m, i| m.with(at: t0 + i.hours) }
  end

  describe Ranking::Elo do
    it "matches the textbook update" do
      scores = described_class.compute([ 1, 2 ], [ match(1, 2, 1.0) ], params("elo"))
      expect(scores[1][0]).to be_within(0.001).of(1516)
      expect(scores[2][0]).to be_within(0.001).of(1484)
      expect(scores[1][1]).to be < Ranking::MAX_UNCERTAINTY
    end

    it "scales updates by weight" do
      half = described_class.compute([ 1, 2 ], [ match(1, 2, 1.0, weight: 0.5) ], params("elo"))
      expect(half[1][0]).to be_within(0.001).of(1508)
    end
  end

  describe Ranking::Glicko2 do
    it "reproduces the example from Glickman's paper" do
      player = Ranking::Glicko2::Player.new(0.0, 200 / Ranking::Glicko2::SCALE, 0.06, nil)
      opponents = [ [ 1400, 30 ], [ 1550, 100 ], [ 1700, 300 ] ].map do |r, rd|
        Ranking::Glicko2::Player.new((r - 1500) / Ranking::Glicko2::SCALE, rd / Ranking::Glicko2::SCALE, 0.06, nil)
      end
      games = opponents.zip([ 1.0, 0.0, 0.0 ]).map { |opp, s| [ opp, s, 1.0 ] }
      described_class.rate!(player, games, 0.5, 0)
      expect(1500 + Ranking::Glicko2::SCALE * player.mu).to be_within(0.05).of(1464.06)
      expect(Ranking::Glicko2::SCALE * player.phi).to be_within(0.05).of(151.52)
      expect(player.sigma).to be_within(0.00001).of(0.05999)
    end

    it "widens the deviation over idle periods" do
      once = described_class.compute([ 1, 2, 3 ], [ match(1, 2, 1.0), match(1, 3, 1.0, at: t0 + 1.day) ], params("glicko2"))
      later = described_class.compute([ 1, 2, 3 ], [ match(1, 2, 1.0), match(1, 3, 1.0, at: t0 + 60.days) ], params("glicko2"))
      expect(later[1][1]).to be > once[1][1]
    end
  end

  describe Ranking::BradleyTerry do
    it "turns a 3:1 record into a 3:1 strength ratio with a negligible prior" do
      matches = [ match(1, 2, 1.0), match(1, 2, 1.0), match(1, 2, 1.0), match(1, 2, 0.0) ]
      scores = described_class.compute([ 1, 2 ], matches, params("bradley_terry", prior: 0.001))
      expect(scores[1][0] - scores[2][0]).to be_within(1).of(400 * Math.log10(3))
    end

    it "keeps unbeaten and unplayed issues finite" do
      scores = described_class.compute([ 1, 2, 3 ], [ match(1, 2, 1.0) ], params("bradley_terry"))
      expect(scores.values.flatten).to all(be_finite)
      expect(scores[3]).to eq([ 1500.0, scores[3][1] ])
      expect(scores[3][1]).to be_within(5).of(Ranking::MAX_UNCERTAINTY)
    end

    it "does not depend on vote order" do
      a = described_class.compute([ 1, 2, 3, 4 ], synthetic_matches, params("bradley_terry"))
      b = described_class.compute([ 1, 2, 3, 4 ], synthetic_matches.reverse, params("bradley_terry"))
      expect(a.transform_values { it.map { |v| v.round(6) } }).to eq(b.transform_values { it.map { |v| v.round(6) } })
    end
  end

  describe Ranking::WengLin do
    it "moves winner up, loser down and shrinks both uncertainties" do
      scores = described_class.compute([ 1, 2 ], [ match(1, 2, 0.0) ], params("weng_lin"))
      expect(scores[2][0]).to be > 1500
      expect(scores[1][0]).to be < 1500
      expect(scores[1][0] + scores[2][0]).to be_within(0.001).of(3000)
      expect(scores[1][1]).to be < Ranking::MAX_UNCERTAINTY
    end

    it "leaves equal ratings equal after a tie" do
      scores = described_class.compute([ 1, 2 ], [ match(1, 2, 0.5) ], params("weng_lin"))
      expect(scores[1][0]).to be_within(0.001).of(scores[2][0])
    end
  end

  Ranking::ALGORITHMS.each_key do |name|
    describe "#{name} on synthetic data" do
      it "recovers the true order deterministically" do
        algorithm = described_class.algorithm(name)
        scores = algorithm.compute([ 1, 2, 3, 4 ], synthetic_matches, params(name))
        expect(scores.sort_by { -it[1][0] }.map(&:first)).to eq([ 1, 2, 3, 4 ])
        expect(algorithm.compute([ 1, 2, 3, 4 ], synthetic_matches, params(name))).to eq(scores)
      end
    end
  end

  describe ".param_errors" do
    it "rejects out-of-range and non-numeric values" do
      expect(described_class.param_errors("elo", { "k" => "500" })).to eq([ "k must be between 1.0 and 200.0" ])
      expect(described_class.param_errors("elo", { "k" => "abc" })).to be_present
      expect(described_class.param_errors("elo", { "k" => "" })).to be_empty
      expect(described_class.params_for("glicko2", {})).to eq("tau" => 0.5, "period_days" => 1.0)
    end
  end
end
