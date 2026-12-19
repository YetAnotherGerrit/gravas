module Ranking
  # Recomputes a board's ranking from the vote log: active votes of the
  # project between issues currently on the board, in time order,
  # each weighted by the voter's weight and the board's decay. Deterministic:
  # the same votes, weights, config and time give the same result.
  class Replay
    Result = Data.define(:ratings, :votes_count, :watermark, :confidence, :params)

    # issue_ids: the issue set to rank instead of the board's current one
    # (used to preview filter changes).
    def initialize(board, now: Time.current, issue_ids: nil)
      @board = board
      @now = now
      @issue_ids = issue_ids
    end

    def call
      issue_ids = @issue_ids&.sort || @board.board_issues.order(:issue_id).pluck(:issue_id)
      rows = @board.project.votes.active.where(issue_low_id: issue_ids, issue_high_id: issue_ids)
        .order(:created_at, :id).pluck(:id, :issue_low_id, :issue_high_id, :outcome, :voter_id, :created_at)
      weights = Weights.new(@board.project).for(rows.map { it[4] })
      matches = rows.filter_map do |_id, low, high, outcome, voter_id, at|
        weight = weights.fetch(voter_id) * decay(at)
        next unless weight.positive?

        Match.new(low:, high:, outcome: { "low" => 1.0, "high" => 0.0, "tie" => 0.5 }.fetch(outcome), weight:, at:)
      end
      params = Ranking.params_for(@board.algorithm, @board.algo_params)
      scores = Ranking.algorithm(@board.algorithm).compute(issue_ids, matches, params)
      counts = Hash.new(0)
      matches.each do |m|
        counts[m.low] += 1
        counts[m.high] += 1
      end
      ordered = scores.sort_by { |id, (score, _)| [ -score, id ] }
      ratings = ordered.each_with_index.map do |(id, (score, uncertainty)), index|
        { issue_id: id, score: score.round(4), uncertainty: uncertainty.round(4), rank: index + 1, matches: counts[id] }
      end
      Result.new(ratings:, votes_count: matches.size, watermark: rows.map(&:first).max,
        confidence: confidence(ratings), params:)
    end

    private

    def decay(at)
      half_life = @board.decay_half_life_days
      return 1.0 unless half_life&.positive?

      age_days = [ (@now - at) / 1.day, 0 ].max
      0.5**(age_days / half_life)
    end

    # 0 = nothing known, 1 = every issue's score is certain.
    def confidence(ratings)
      return 0.0 if ratings.empty?

      1.0 - ratings.sum { [ it[:uncertainty] / MAX_UNCERTAINTY, 1.0 ].min } / ratings.size
    end
  end
end
