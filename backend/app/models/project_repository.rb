class ProjectRepository < ApplicationRecord
  belongs_to :project
  belongs_to :repository
  belongs_to :added_by, class_name: "User", optional: true

  validates :repository_id, uniqueness: { scope: :project_id }
end
