# One voter's comparison of two issues on a (project, criterion). A new vote on
# the same pair supersedes the earlier one; voided votes stay for the audit.
class Vote < ApplicationRecord
  OUTCOMES = %w[low high tie].freeze

  belongs_to :project
  belongs_to :voter, class_name: "User"
  belongs_to :issue_low, class_name: "Issue"
  belongs_to :issue_high, class_name: "Issue"
  belongs_to :origin_board, class_name: "Board", optional: true

  validates :outcome, inclusion: { in: OUTCOMES }
  validates :criterion_key, :matchup_nonce, presence: true

  scope :active, -> { where(superseded_at: nil, voided_at: nil) }

  def self.ordered_pair(a, b) = [ a, b ].minmax
end
