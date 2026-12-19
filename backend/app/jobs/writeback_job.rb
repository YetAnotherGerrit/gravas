# Writes one board's ranking back to the forge (see Writeback), or, with
# `cleanup`, removes what a deleted board wrote.
class WritebackJob < ApplicationJob
  queue_as :sync
  limits_concurrency to: 1, key: ->(board_id, **) { "writeback-#{board_id || 'cleanup'}" }, duration: 1.hour

  def perform(board_id, cleanup: nil)
    return Writeback.cleanup(cleanup) if cleanup

    board = Board.find_by(id: board_id)
    Writeback.new(board).run if board
  rescue Forge::RateLimited => e
    self.class.set(wait_until: e.reset_at + 5.seconds).perform_later(board_id, cleanup:)
  end
end
