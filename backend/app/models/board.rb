# A ranking of a project's issues: a filter selects the issues, a criterion
# ("prompt") is what voters compare them on.
class Board < ApplicationRecord
  VISIBILITIES = %w[public voters admins].freeze
  RANKING_FIELDS = %w[algorithm algo_params decay_half_life_days].freeze

  belongs_to :project
  belongs_to :live_snapshot, class_name: "RatingSnapshot", optional: true
  has_many :board_issues, dependent: :delete_all
  has_many :issues, through: :board_issues
  has_many :exclusions, class_name: "BoardExclusion", dependent: :delete_all
  has_many :skips, dependent: :delete_all
  has_many :rating_snapshots, dependent: :delete_all

  normalizes :criterion_key, with: ->(k) { k.to_s.strip.downcase }

  validates :name, presence: true, length: { maximum: 100 }
  validates :prompt, presence: true, length: { maximum: 500 }
  validates :criterion_key, presence: true, length: { maximum: 60 }, format: { with: /\A[a-z0-9]+(?:[-_][a-z0-9]+)*\z/ }
  validates :algorithm, inclusion: { in: Ranking::ALGORITHMS.keys }
  validates :visibility, inclusion: { in: VISIBILITIES }
  validates :coverage_k, numericality: { only_integer: true, in: 1..20 }
  validates :revote_after_days, numericality: { only_integer: true, in: 1..3650 }, allow_nil: true
  validates :decay_half_life_days, numericality: { only_integer: true, in: 1..3650 }, allow_nil: true
  validate :filter_is_valid
  validate :algo_params_are_valid

  before_validation :normalize_filter
  before_validation { self.criterion_key = name.to_s.parameterize(separator: "_").first(60) if criterion_key.blank? }
  before_validation { self.algo_params = algo_params.to_h.slice(*Ranking::ALGORITHMS.fetch(algorithm, {}).keys) }
  before_destroy { update_columns(live_snapshot_id: nil) }

  # Boards whose ranking should be recomputed soon. Only boards without a
  # pending request are enqueued, so bursts of votes coalesce into one run.
  def self.request_recompute(ids, wait: 30.seconds)
    ids = Array(ids)
    return [] if ids.empty?

    sql = sanitize_sql([ "UPDATE boards SET recompute_requested_at = ? WHERE id IN (?) AND recompute_requested_at IS NULL RETURNING id",
                         Time.current, ids ])
    connection.select_values(sql).each { RecomputeBoardJob.set(wait:).perform_later(it) }
  end

  # Boards the user may see. Project admins see all of their project's
  # boards; everyone else sees a board unless it holds issues from a private
  # repository the user has no access to at the forge.
  def self.visible_to(user)
    return none unless user
    return all if user.instance_admin?

    admin_projects = ProjectMembership.admins.where(user_id: user.id).select(:project_id)
    hidden = sanitize_sql([ <<~SQL, user.id ])
      EXISTS (
        SELECT 1 FROM board_issues bi
        JOIN issues i ON i.id = bi.issue_id
        JOIN repositories r ON r.id = i.repository_id AND r.private
        WHERE bi.board_id = boards.id
          AND NOT EXISTS (
            SELECT 1 FROM repository_permissions rp
            WHERE rp.repository_id = r.id AND rp.user_id = ? AND rp.role <> 'none'
          )
      )
    SQL
    where(project_id: admin_projects).or(where.not(Arel.sql(hidden)))
  end

  # Boards whose ranking anyone may see without login (see #ranking_public?).
  def self.ranking_public
    private_boards = BoardIssue.joins(issue: :repository).where(repositories: { private: true }).select(:board_id)
    where(visibility: "public").where.not(id: private_boards)
  end

  def board_filter
    BoardFilter.new(filter, project:)
  end

  # Votes are shared by all boards of the project with the same criterion.
  def votes
    Vote.where(project_id:, criterion_key:)
  end

  # Boards sharing this board's votes (including itself).
  def sibling_ids
    Board.where(project_id:, criterion_key:).pluck(:id)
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

  def visible_to?(user)
    return false unless user
    return true if project.admin?(user)

    Board.visible_to(user).exists?(id:)
  end

  def votable_by?(user) = visible_to?(user)

  # "public" rankings are only public while the board holds no private
  # issues; otherwise they fall back to "voters".
  def ranking_visible_to?(user)
    case visibility
    when "public" then !private_issues? || visible_to?(user)
    when "voters" then visible_to?(user)
    else project.admin?(user)
    end
  end

  def ranking_public?
    visibility == "public" && !private_issues?
  end

  private

  def normalize_filter
    self.filter = BoardFilter.normalize(filter)
  end

  def filter_is_valid
    board_filter.errors.each { |message| errors.add(:filter, message) }
  end

  def algo_params_are_valid
    Ranking.param_errors(algorithm, algo_params).each { errors.add(:algo_params, it) }
  end
end
