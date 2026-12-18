# A GitHub or GitLab server this Gravas instance can log in with and sync from.
# github.com is configured as a GitHub App (manifest flow in the setup wizard);
# each GitLab server (gitlab.com or self-hosted) needs an OAuth application.
class ForgeInstance < ApplicationRecord
  KINDS = %w[github gitlab].freeze
  GITLAB_DEFAULT_SCOPES = "read_user read_api".freeze

  has_many :identities, dependent: :restrict_with_error
  has_many :issue_repositories, class_name: "Repository", dependent: :restrict_with_error

  encrypts :client_secret, :private_key, :webhook_secret

  normalizes :base_url, with: ->(url) { url.to_s.strip.delete_suffix("/") }

  validates :kind, inclusion: { in: KINDS }
  validates :name, :client_id, :client_secret, presence: true
  validates :base_url, presence: true, uniqueness: true, format: { with: %r{\Ahttps?://[^/\s]+(/[^\s]*)?\z} }
  validate :https_outside_development

  before_validation :default_api_url, :default_scopes

  scope :enabled, -> { where(enabled: true) }

  def github? = kind == "github"
  def gitlab? = kind == "gitlab"

  def host
    URI(base_url).host
  end

  def api_url
    super.presence || derived_api_url
  end

  def adapter
    Forge.adapter_for(self)
  end

  private

  def default_api_url
    self[:api_url] = derived_api_url if self[:api_url].blank?
  end

  def derived_api_url
    return if base_url.blank?
    return "#{base_url}/api/v4" if gitlab?
    base_url == "https://github.com" ? "https://api.github.com" : "#{base_url}/api/v3"
  end

  def default_scopes
    self.scopes = GITLAB_DEFAULT_SCOPES if gitlab? && scopes.blank?
  end

  def https_outside_development
    return if Rails.env.local? || base_url.to_s.start_with?("https://")
    errors.add(:base_url, :https_required)
  end
end
