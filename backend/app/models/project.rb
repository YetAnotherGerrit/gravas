class Project < ApplicationRecord
  belongs_to :created_by, class_name: "User", optional: true
  has_many :project_repositories, dependent: :destroy
  has_many :repositories, through: :project_repositories
  has_many :memberships, class_name: "ProjectMembership", dependent: :destroy
  has_many :admins, -> { merge(ProjectMembership.admins) }, through: :memberships, source: :user
  has_many :boards, dependent: :destroy
  has_many :weight_overrides, dependent: :delete_all
  has_many :votes # shared by all boards of the project
  has_many :skips
  has_many :invites, class_name: "ProjectInvite", dependent: :delete_all

  normalizes :slug, with: ->(s) { s.to_s.strip.downcase }

  validates :name, presence: true, length: { maximum: 100 }
  validates :slug, presence: true, uniqueness: true, length: { maximum: 60 },
    format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }, exclusion: { in: %w[new] }
  validates :description, length: { maximum: 2000 }
  validates :revote_after_days, numericality: { only_integer: true, in: 1..3650 }, allow_nil: true
  validate { VoterPolicy.errors(voter_policy).each { errors.add(:voter_policy, it) } }
  before_validation { self.voter_policy = VoterPolicy.normalize(voter_policy) }

  before_validation { self.slug = name.to_s.parameterize.first(60).delete_suffix("-") if slug.blank? }

  def to_param = slug

  # The projects a user takes part in: as an admin or by voting or skipping.
  # Projects are reached through their own address; only instance admins
  # list them all.
  def self.involving(user)
    return none unless user

    where(id: ProjectMembership.where(user_id: user.id).select(:project_id))
      .or(where(id: Vote.where(voter_id: user.id).select(:project_id)))
      .or(where(id: Skip.where(voter_id: user.id).select(:project_id)))
  end

  def policy = VoterPolicy.new(self)

  # How long a decided or skipped pair stays out of a voter's queue; nil
  # means for good.
  def revote_window = revote_after_days&.days

  def admin?(user)
    return false unless user
    user.instance_admin? || memberships.admins.exists?(user_id: user.id)
  end

  def issues
    Issue.where(repository_id: project_repositories.select(:repository_id))
  end
end
