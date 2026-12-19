module Ranking
  # Bradley-Terry strengths fitted with weighted MM iterations (Hunter 2004).
  # Ties count as half a win for each side. A weak prior (prior x a tie
  # against a fixed pivot of strength 1) keeps disconnected or unbeaten issues
  # finite and anchors the scale. Uncertainty comes from the diagonal of the
  # Fisher information. Order of votes does not matter.
  #
  # Votes are first aggregated per pair into flat arrays, so one iteration is
  # a single pass over the distinct pairs.
  module BradleyTerry
    MAX_ITERATIONS = 1000
    TOLERANCE = 1e-5 # max change of log-strength; ~0.002 Elo points
    ELO = 400.0 / Math.log(10)

    module_function

    def compute(issue_ids, matches, params)
      prior = params.fetch("prior")
      index = issue_ids.each_with_index.to_h
      size = issue_ids.size
      wins = Array.new(size, prior / 2.0)
      pair_games = Hash.new(0.0)
      matches.each do |m|
        i = index[m.low]
        j = index[m.high]
        next unless i && j

        pair_games[[ i, j ]] += m.weight
        wins[i] += m.weight * m.outcome
        wins[j] += m.weight * (1.0 - m.outcome)
      end
      left = pair_games.keys.map(&:first)
      right = pair_games.keys.map(&:last)
      games = pair_games.values

      strength = Array.new(size, 1.0)
      MAX_ITERATIONS.times do
        denominator = strength.map { prior / (it + 1.0) }
        games.each_index do |k|
          i = left[k]
          j = right[k]
          share = games[k] / (strength[i] + strength[j])
          denominator[i] += share
          denominator[j] += share
        end
        change = 0.0
        size.times do |i|
          updated = wins[i] / denominator[i]
          delta = (Math.log(updated) - Math.log(strength[i])).abs
          change = delta if delta > change
          strength[i] = updated
        end
        break if change < TOLERANCE
      end

      info = strength.map { prior * it / (it + 1.0)**2 }
      games.each_index do |k|
        i = left[k]
        j = right[k]
        term = games[k] * strength[i] * strength[j] / (strength[i] + strength[j])**2
        info[i] += term
        info[j] += term
      end
      issue_ids.each_with_index.to_h do |id, i|
        [ id, [ DEFAULT_SCORE + ELO * Math.log(strength[i]), [ ELO / Math.sqrt(info[i]), MAX_UNCERTAINTY ].min ] ]
      end
    end
  end
end
