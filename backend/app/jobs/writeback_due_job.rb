# Hourly: starts write-back for boards whose interval (hourly, daily,
# weekly) has passed.
class WritebackDueJob < ApplicationJob
  queue_as :sync

  def perform
    Writeback.due_boards.each { WritebackJob.perform_later(it.id) }
  end
end
