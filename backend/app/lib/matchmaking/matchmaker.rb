module Matchmaking
  # Picks the next pair of issues for one voter on one board.
  #
  # A pair is "covered" for the voter while it has an active vote or a skip
  # (both per project) younger than the project's revote window. An issue's
  # coverage is how many of its pairs the voter has decided. The voter is done
  # when no issue below k (coverage_k, capped at N-1) has an uncovered pair
  # left.
  #
  # Issue A: lowest coverage first, then highest uncertainty (new issues have
  # no rating yet and come first). Issue B: an uncovered partner of A, lowest
  # coverage first; among those, a softmax draw that favours close scores and
  # high combined uncertainty, so votes go where they teach the most.
  class Matchmaker
    Result = Data.define(:pair, :progress, :next_eligible_at) do
      def done? = pair.nil?
    end

    def initialize(board, user, now: Time.current, random: Random.new)
      @board = board
      @user = user
      @now = now
      @random = random
    end

    def call
      ids = @board.board_issues.pluck(:issue_id)
      n = ids.size
      k = n < 2 ? 0 : [ @board.coverage_k, n - 1 ].min
      coverage = Hash.new(0)
      blocked = Hash.new { |h, key| h[key] = Set.new }
      expiries = []

      decided_pairs(ids).each do |low, high, at|
        coverage[low] += 1
        coverage[high] += 1
        block(blocked, low, high)
        expiries << at
      end
      skipped_pairs(ids).each do |low, high, at|
        block(blocked, low, high)
        expiries << at
      end

      @ratings = ratings
      pair = pick(ids, k, coverage, blocked)
      progress = progress(ids, k, coverage).merge(confidence: @board.live_snapshot&.confidence&.round(3))
      next_eligible_at = (expiries.min + revote_window if pair.nil? && revote_window && expiries.any?)
      Result.new(pair:, progress:, next_eligible_at:)
    end

    private

    def revote_window = @board.project.revote_window

    def window_start
      revote_window && @now - revote_window
    end

    def decided_pairs(ids)
      scope = @board.project.votes.active.where(voter_id: @user.id, issue_low_id: ids, issue_high_id: ids)
      scope = scope.where(created_at: window_start..) if window_start
      scope.pluck(:issue_low_id, :issue_high_id, :created_at)
    end

    def skipped_pairs(ids)
      scope = @board.project.skips.where(voter_id: @user.id, issue_low_id: ids, issue_high_id: ids)
      scope = scope.where(created_at: window_start..) if window_start
      scope.pluck(:issue_low_id, :issue_high_id, :created_at)
    end

    def block(blocked, a, b)
      blocked[a] << b
      blocked[b] << a
    end

    # issue_id => [score, uncertainty] from the live snapshot.
    def ratings
      return {} unless @board.live_snapshot_id

      Rating.where(rating_snapshot_id: @board.live_snapshot_id).pluck(:issue_id, :score, :uncertainty)
        .to_h { |id, score, uncertainty| [ id, [ score, uncertainty ] ] }
    end

    def rating(id) = @ratings.fetch(id, [ Ranking::DEFAULT_SCORE, Ranking::MAX_UNCERTAINTY ])

    def pick(ids, k, coverage, blocked)
      return nil if k.zero?

      order = ids.shuffle(random: @random).each_with_index
        .sort_by { |id, i| [ coverage[id], -rating(id)[1].round, i ] }.map(&:first)
      a = order.find { coverage[it] < k && blocked[it].size < ids.size - 1 }
      return nil unless a

      partners = order.reject { it == a || blocked[a].include?(it) }
      lowest = partners.map { coverage[it] }.min
      b = softmax_pick(a, partners.select { coverage[it] == lowest })
      [ a, b ].shuffle(random: @random)
    end

    # Utility: close scores and high combined uncertainty, on a scale where
    # one Elo-like standard deviation (350) is worth one unit.
    def softmax_pick(a, candidates)
      score_a, sigma_a = rating(a)
      utilities = candidates.map do |c|
        score_c, sigma_c = rating(c)
        -(score_a - score_c).abs / 200.0 + (sigma_a + sigma_c) / (2 * Ranking::MAX_UNCERTAINTY)
      end
      top = utilities.max
      weights = utilities.map { Math.exp(it - top) }
      target = @random.rand * weights.sum
      candidates.each_with_index do |c, i|
        target -= weights[i]
        return c if target <= 0
      end
      candidates.last
    end

    def progress(ids, k, coverage)
      covered = ids.sum { [ coverage[it], k ].min }
      target = ids.size * k
      { issues: ids.size, k:, covered:, target:,
        complete_issues: ids.count { coverage[it] >= k },
        votes: coverage.values.sum / 2,
        percent: target.zero? ? 100 : (100.0 * covered / target).floor }
    end
  end
end
