module Matchmaking
  # Picks the next pair of issues for one voter on one board.
  #
  # A pair is "covered" for the voter while it has an active vote (or, on this
  # board, a skip) younger than the board's revote window. An issue's coverage
  # is how many of its pairs the voter has decided. The voter is done when no
  # issue below k (coverage_k, capped at N-1) has an uncovered pair left.
  #
  # Issue A: lowest coverage first. Issue B: an uncovered partner of A, again
  # lowest coverage first. Ties are broken at random. Once ratings exist
  # (Milestone 5), close scores and high uncertainty will be preferred.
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

      pair = pick(ids, k, coverage, blocked)
      progress = progress(ids, k, coverage)
      next_eligible_at = (expiries.min + @board.revote_window if pair.nil? && @board.revote_window && expiries.any?)
      Result.new(pair:, progress:, next_eligible_at:)
    end

    private

    def window_start
      @board.revote_window && @now - @board.revote_window
    end

    def decided_pairs(ids)
      scope = @board.votes.active.where(voter_id: @user.id, issue_low_id: ids, issue_high_id: ids)
      scope = scope.where(created_at: window_start..) if window_start
      scope.pluck(:issue_low_id, :issue_high_id, :created_at)
    end

    def skipped_pairs(ids)
      scope = @board.skips.where(voter_id: @user.id, issue_low_id: ids, issue_high_id: ids)
      scope = scope.where(created_at: window_start..) if window_start
      scope.pluck(:issue_low_id, :issue_high_id, :created_at)
    end

    def block(blocked, a, b)
      blocked[a] << b
      blocked[b] << a
    end

    def pick(ids, k, coverage, blocked)
      return nil if k.zero?

      order = by_coverage(ids, coverage)
      a = order.find { coverage[it] < k && blocked[it].size < ids.size - 1 }
      return nil unless a

      b = order.find { it != a && !blocked[a].include?(it) }
      [ a, b ].shuffle(random: @random)
    end

    # Lowest coverage first, random among equals.
    def by_coverage(ids, coverage)
      ids.shuffle(random: @random).each_with_index.sort_by { |id, i| [ coverage[id], i ] }.map(&:first)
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
