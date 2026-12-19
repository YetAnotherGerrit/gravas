# Rebuilds board_issues for a board: issues matching its filter, minus
# exclusions. Only the difference is written.
class BoardMaterializer
  def initialize(board)
    @board = board
  end

  def call
    wanted = @board.board_filter.scope.where.not(id: @board.exclusions.select(:issue_id)).pluck(:id).to_set
    Board.transaction do
      current = @board.board_issues.pluck(:issue_id).to_set
      removed = current - wanted
      added = wanted - current
      @board.board_issues.where(issue_id: removed.to_a).delete_all if removed.any?
      if added.any?
        now = Time.current
        BoardIssue.insert_all(added.map { { board_id: @board.id, issue_id: it, created_at: now } },
          unique_by: %i[board_id issue_id])
      end
      @board.update_columns(issues_count: wanted.size, materialized_at: Time.current)
      { added: added.size, removed: removed.size, total: wanted.size }
    end.tap { |result| Board.request_recompute(@board.id) if result[:added].positive? || result[:removed].positive? }
  end
end
