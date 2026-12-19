# A user's permission on a repository at the forge, normalized across forges:
#   GitHub: admin, maintain, write, triage, read
#   GitLab: Owner -> admin, Maintainer -> maintain, Developer -> write,
#           Reporter/Planner -> triage, Guest -> read
class RepositoryPermission < ApplicationRecord
  ROLES = %w[none read triage write maintain admin].freeze # ascending

  belongs_to :repository
  belongs_to :user

  validates :role, inclusion: { in: ROLES }

  def self.highest(roles) = roles.max_by { ROLES.index(it) || 0 } || "none"
end
