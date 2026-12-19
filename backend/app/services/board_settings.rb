# Saves a board's settings and does what follows from them: rebuild the
# issue set when the filter changed, recompute the ranking when anything
# affecting it changed, and record a history version.
class BoardSettings
  def initialize(board, user:)
    @board = board
    @user = user
  end

  # true when saved; false with errors on the board
  def save(attributes, reverted_from: nil)
    @board.assign_attributes(attributes)
    new_board = @board.new_record?
    return false unless @board.save

    BoardMaterializer.new(@board).call if new_board || @board.saved_change_to_filter?
    Board.request_recompute(@board.id, wait: 0) if !new_board && @board.saved_changes.keys.intersect?(Board::RANKING_FIELDS)
    BoardConfigVersion.record!(@board, user: @user, reverted_from:)
    # New write-back settings apply right away (also cleaning up when off).
    WritebackJob.perform_later(@board.id) if !new_board && @board.saved_change_to_writeback?
    true
  end

  def revert(version)
    save(version.config.slice(*BoardConfigVersion::KEYS), reverted_from: version.number)
  end
end
