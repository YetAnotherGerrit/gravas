class Issue < ApplicationRecord
  STATES = %w[open closed deleted].freeze

  belongs_to :repository
  has_many :board_issues, dependent: :delete_all
  has_many :board_exclusions, dependent: :delete_all

  validates :forge_issue_id, presence: true, uniqueness: { scope: :repository_id }
  validates :number, :title, :html_url, presence: true
  validates :state, inclusion: { in: STATES }

  scope :open, -> { where(state: "open") }
end
