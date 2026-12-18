class ProjectMembership < ApplicationRecord
  ROLES = %w[admin].freeze

  belongs_to :project
  belongs_to :user

  validates :role, inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :project_id }

  scope :admins, -> { where(role: "admin") }
end
