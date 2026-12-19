# One saved state of a board's settings. Version 1 is the board as created;
# every save that changes something adds the next number.
class BoardConfigVersion < ApplicationRecord
  KEYS = %w[name filter coverage_k algorithm algo_params decay_half_life_days visibility writeback].freeze

  belongs_to :board
  belongs_to :created_by, class_name: "User", optional: true

  def self.config_of(board) = KEYS.to_h { [ it, board.public_send(it) ] }

  # Records the board's current settings if they differ from the latest
  # version. Returns the new version or nil.
  def self.record!(board, user:, reverted_from: nil)
    config = config_of(board).as_json
    latest = board.config_versions.order(:number).last
    # Versions from before a key existed count as unchanged for it.
    changed = latest ? KEYS.reject { latest.config.fetch(it, config[it]) == config[it] } : []
    return nil if latest && changed.empty?

    board.config_versions.create!(number: (latest&.number || 0) + 1, config:, changed_keys: changed,
      created_by: user, reverted_from:, created_at: Time.current)
  end
end
