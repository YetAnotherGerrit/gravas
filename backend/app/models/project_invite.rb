# A person allowed to vote in a project whose voter rule is "invited only".
class ProjectInvite < ApplicationRecord
  belongs_to :project
  belongs_to :forge_instance
  belongs_to :added_by, class_name: "User", optional: true

  normalizes :login, with: ->(l) { l.to_s.strip.downcase }
  validates :login, presence: true, length: { maximum: 100 }, uniqueness: { scope: %i[project_id forge_instance_id] }

  def handle = "#{forge_instance.host}:#{login}"
end
