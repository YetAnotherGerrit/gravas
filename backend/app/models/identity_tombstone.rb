# The pseudonymized trace of a deleted account's forge identity: a keyed
# hash linking it to the anonymized user who holds its votes. Kept for
# GRAVAS_TOMBSTONE_RETENTION_DAYS (default: forever; see PrivacyRetentionJob) to prevent double votes.
class IdentityTombstone < ApplicationRecord
  belongs_to :user

  scope :current, -> { where(expires_at: nil).or(where(expires_at: Time.current..)) }

  def self.hmac_for(forge_instance, forge_uid)
    OpenSSL::HMAC.hexdigest("SHA256", key, "#{forge_instance.host}:#{forge_uid}")
  end

  # Anonymized users whose votes belong to the same person as these identities.
  def self.user_ids_for(identities)
    hmacs = Array(identities).map { hmac_for(it.forge_instance, it.forge_uid) }
    hmacs.empty? ? [] : current.where(uid_hmac: hmacs).distinct.pluck(:user_id)
  end

  def self.key
    ENV["GRAVAS_HMAC_KEY"].presence || Rails.application.key_generator.generate_key("gravas identity tombstones", 32)
  end
end
