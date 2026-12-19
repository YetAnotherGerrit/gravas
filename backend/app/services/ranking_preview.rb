# Compares a board's current ranking with the one proposed settings would
# give (filter, algorithm, parameters, half-life). Computed on the spot from
# the vote log; nothing is saved.
class RankingPreview
  LIMIT = 50

  def initialize(board, proposed)
    @board = board
    @proposed = proposed
  end

  def call
    now = Time.current
    current = ranks(Ranking::Replay.new(@board, now:).call)
    issue_ids = @proposed.board_filter.scope.where.not(id: @board.exclusions.select(:issue_id)).pluck(:id)
    proposed = ranks(Ranking::Replay.new(@proposed, now:, issue_ids:).call)

    moved = (current.keys & proposed.keys).filter_map do |id|
      delta = current[id] - proposed[id]
      { issue_id: id, from: current[id], to: proposed[id], delta: } unless delta.zero?
    end
    added = (proposed.keys - current.keys).map { { issue_id: it, from: nil, to: proposed[it], delta: nil } }
    removed = (current.keys - proposed.keys).map { { issue_id: it, from: current[it], to: nil, delta: nil } }
    changes = (added + removed + moved.sort_by { [ -it[:delta].abs, it[:to] ] }).first(LIMIT)

    { current_count: current.size, proposed_count: proposed.size, moved_count: moved.size,
      added_count: added.size, removed_count: removed.size,
      top10_kept: (top(current) & top(proposed)).size, changes: }
  end

  private

  def ranks(result) = result.ratings.to_h { [ it[:issue_id], it[:rank] ] }
  def top(ranks) = ranks.select { |_, rank| rank <= 10 }.keys
end
