# A forge repository whose issues Gravas caches. Shared by all projects that
# link it; removed from a project, it stays cached until no project uses it.
class Repository < ApplicationRecord
  SYNC_STATUSES = %w[pending ok error].freeze

  belongs_to :forge_instance
  belongs_to :connected_by, class_name: "Identity", optional: true
  has_many :issues, dependent: :delete_all
  has_many :project_repositories, dependent: :restrict_with_error
  has_many :projects, through: :project_repositories

  encrypts :webhook_secret

  validates :forge_repo_id, presence: true, uniqueness: { scope: :forge_instance_id }
  validates :full_path, :html_url, presence: true
  validates :sync_status, inclusion: { in: SYNC_STATUSES }

  delegate :adapter, to: :forge_instance

  def boards
    Board.where(project_id: project_repositories.select(:project_id))
  end

  def webhook_url(base_url)
    "#{base_url}/webhooks/#{forge_instance.kind}/#{forge_instance.id}"
  end
end
