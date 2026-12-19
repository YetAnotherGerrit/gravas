# Recomputes one board's ranking. Requests are coalesced: Board.request_recompute
# only enqueues when no recompute is pending, and this job clears the flag
# before computing, so votes arriving meanwhile schedule exactly one more run.
class RecomputeBoardJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(board_id) { "recompute-board-#{board_id}" }, duration: 15.minutes

  def perform(board_id)
    board = Board.find_by(id: board_id)
    return unless board

    Board.where(id: board.id).update_all(recompute_requested_at: nil)
    RankingSnapshotter.new(board).call
  end
end
