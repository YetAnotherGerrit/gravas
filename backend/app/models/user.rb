class User < ApplicationRecord
  has_many :identities, dependent: :destroy

  scope :instance_admins, -> { where(instance_admin: true) }
  scope :active, -> { where(anonymized_at: nil) }

  def display_name
    name.presence || identities.first&.login || "user-#{id}"
  end
end
