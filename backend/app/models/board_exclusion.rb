class BoardExclusion < ApplicationRecord
  belongs_to :board
  belongs_to :issue
  belongs_to :excluded_by, class_name: "User", optional: true

  validates :issue_id, uniqueness: { scope: :board_id }
  validates :reason, length: { maximum: 200 }
end
