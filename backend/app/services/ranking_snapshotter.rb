# Computes a board's ranking and swaps it in as the live snapshot.
class RankingSnapshotter
  def initialize(board)
    @board = board
  end

  def call
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = Ranking::Replay.new(@board).call
    duration_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    Board.transaction do
      snapshot = @board.rating_snapshots.create!(kind: "live", algorithm: @board.algorithm, params: result.params,
        votes_count: result.votes_count, vote_watermark: result.watermark, confidence: result.confidence,
        duration_ms:, computed_at: Time.current)
      Rating.insert_all(result.ratings.map { it.merge(rating_snapshot_id: snapshot.id) }) if result.ratings.any?
      previous = @board.live_snapshot_id
      @board.update_columns(live_snapshot_id: snapshot.id)
      RatingSnapshot.where(board_id: @board.id, kind: "live").where.not(id: snapshot.id).delete_all if previous
      snapshot
    end
  end
end
