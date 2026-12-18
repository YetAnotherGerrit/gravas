# A ranking of a project's issues: a filter selects the issues, a criterion
# ("prompt") is what voters compare them on.
class Board < ApplicationRecord
  VISIBILITIES = %w[public voters admins].freeze
  ALGORITHMS = %w[elo glicko2 bradley_terry weng_lin].freeze

  belongs_to :project
  has_many :board_issues, dependent: :delete_all
  has_many :issues, through: :board_issues
  has_many :exclusions, class_name: "BoardExclusion", dependent: :delete_all

  normalizes :criterion_key, with: ->(k) { k.to_s.strip.downcase }

  validates :name, presence: true, length: { maximum: 100 }
  validates :prompt, presence: true, length: { maximum: 500 }
  validates :criterion_key, presence: true, length: { maximum: 60 }, format: { with: /\A[a-z0-9]+(?:[-_][a-z0-9]+)*\z/ }
  validates :algorithm, inclusion: { in: ALGORITHMS }
  validates :visibility, inclusion: { in: VISIBILITIES }
  validates :coverage_k, numericality: { only_integer: true, in: 1..20 }
  validate :filter_is_valid

  before_validation :normalize_filter
  before_validation { self.criterion_key = name.to_s.parameterize(separator: "_").first(60) if criterion_key.blank? }

  def board_filter
    BoardFilter.new(filter, project:)
  end

  private

  def normalize_filter
    self.filter = BoardFilter.normalize(filter)
  end

  def filter_is_valid
    board_filter.errors.each { |message| errors.add(:filter, message) }
  end
end
