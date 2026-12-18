class MaterializeBoardJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(board_id) { "board-#{board_id}" }, duration: 5.minutes

  def self.enqueue_for(repository)
    repository.boards.pluck(:id).each { perform_later(it) }
  end

  def perform(board_id)
    board = Board.find_by(id: board_id)
    BoardMaterializer.new(board).call if board
  end
end
