# With decay, rankings change as votes age even without new votes.
class RecomputeDecayingBoardsJob < ApplicationJob
  queue_as :default

  def perform
    Board.request_recompute(Board.where.not(decay_half_life_days: nil).pluck(:id), wait: 0)
  end
end
