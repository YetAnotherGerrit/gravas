# A ranking of a project's issues: a filter selects the issues, a criterion
# ("prompt") is what voters compare them on.
class Board < ApplicationRecord
  VISIBILITIES = %w[public voters admins].freeze
  ALGORITHMS = %w[elo glicko2 bradley_terry weng_lin].freeze

  belongs_to :project
  has_many :board_issues, dependent: :delete_all
  has_many :issues, through: :board_issues
  has_many :exclusions, class_name: "BoardExclusion", dependent: :delete_all
  has_many :skips, dependent: :delete_all

  normalizes :criterion_key, with: ->(k) { k.to_s.strip.downcase }

  validates :name, presence: true, length: { maximum: 100 }
  validates :prompt, presence: true, length: { maximum: 500 }
  validates :criterion_key, presence: true, length: { maximum: 60 }, format: { with: /\A[a-z0-9]+(?:[-_][a-z0-9]+)*\z/ }
  validates :algorithm, inclusion: { in: ALGORITHMS }
  validates :visibility, inclusion: { in: VISIBILITIES }
  validates :coverage_k, numericality: { only_integer: true, in: 1..20 }
  validates :revote_after_days, numericality: { only_integer: true, in: 1..3650 }, allow_nil: true
  validate :filter_is_valid

  before_validation :normalize_filter
  before_validation { self.criterion_key = name.to_s.parameterize(separator: "_").first(60) if criterion_key.blank? }

  def board_filter
    BoardFilter.new(filter, project:)
  end

  # Boards the user may see (see #visible_to?), as one query.
  def self.visible_to(user)
    return none unless user
    return all if user.instance_admin?

    admin_projects = ProjectMembership.admins.where(user_id: user.id).select(:project_id)
    private_boards = BoardIssue.joins(issue: :repository).where(repositories: { private: true }).select(:board_id)
    where(project_id: admin_projects).or(where.not(id: private_boards))
  end

  # Votes are shared by all boards of the project with the same criterion.
  def votes
    Vote.where(project_id:, criterion_key:)
  end

  # How long a decided (or skipped) pair stays out of a voter's queue; nil
  # means for good. revote_after_days wins, else the decay half-life.
  def revote_window
    days = revote_after_days.presence || decay_half_life_days.presence
    days&.days
  end

  def private_issues?
    Repository.where(private: true, id: issues.select(:repository_id)).exists?
  end

  # Until the visibility rules arrive, boards that contain issues from private
  # repositories are only shown to project admins.
  def visible_to?(user)
    return false unless user
    project.admin?(user) || !private_issues?
  end

  def votable_by?(user) = visible_to?(user)

  private

  def normalize_filter
    self.filter = BoardFilter.normalize(filter)
  end

  def filter_is_valid
    board_filter.errors.each { |message| errors.add(:filter, message) }
  end
end
