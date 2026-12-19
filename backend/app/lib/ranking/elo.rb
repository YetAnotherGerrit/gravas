module Ranking
  # Classic Elo in vote order; each update is scaled by the vote's weight.
  # Uncertainty shrinks with the weighted number of matches.
  module Elo
    module_function

    def compute(issue_ids, matches, params)
      k = params.fetch("k")
      rating = Hash.new(DEFAULT_SCORE)
      played = Hash.new(0.0)
      matches.each do |m|
        expected = 1.0 / (1.0 + 10**((rating[m.high] - rating[m.low]) / 400.0))
        delta = k * m.weight * (m.outcome - expected)
        rating[m.low] += delta
        rating[m.high] -= delta
        played[m.low] += m.weight
        played[m.high] += m.weight
      end
      issue_ids.to_h { [ it, [ rating[it], MAX_UNCERTAINTY / Math.sqrt(1.0 + played[it]) ] ] }
    end
  end
end
