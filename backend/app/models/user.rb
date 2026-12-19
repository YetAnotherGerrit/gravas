class User < ApplicationRecord
  has_many :identities, dependent: :destroy

  scope :instance_admins, -> { where(instance_admin: true) }
  scope :active, -> { where(anonymized_at: nil) }

  def display_name
    return I18n.t("gravas.deleted_user") if anonymized_at?

    name.presence || identities.first&.login || "user-#{id}"
  end
end
