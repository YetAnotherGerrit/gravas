# A forge account (GitHub or GitLab user) linked to a Gravas user. One user can
# link several identities; each forge account belongs to at most one user, which
# prevents double voting across forges.
class Identity < ApplicationRecord
  belongs_to :user
  belongs_to :forge_instance

  encrypts :access_token, :refresh_token

  validates :forge_uid, presence: true, uniqueness: { scope: :forge_instance_id }
  validates :login, presence: true

  # "github.com:octocat", the format GRAVAS_INSTANCE_ADMINS uses.
  def handle
    "#{forge_instance.host}:#{login}"
  end

  def token_expired?(leeway: 60.seconds)
    token_expires_at.present? && token_expires_at < leeway.from_now
  end

  # The access token, refreshed first if it has expired (GitHub: 8 h, GitLab: 2 h).
  # Raises Forge::OAuthError when the refresh token is gone or revoked: the user
  # has to log in again.
  def fresh_access_token!
    return access_token unless token_expired?
    raise Forge::OAuthError.new("no refresh token", code: "reauth_required") if refresh_token.blank?

    with_lock do
      next access_token unless token_expired? # another process refreshed it meanwhile

      token = forge_instance.adapter.refresh_token(refresh_token)
      update!(access_token: token.access_token, refresh_token: token.refresh_token || refresh_token,
        token_expires_at: token.expires_at,
        refresh_token_expires_at: token.refresh_token_expires_at || refresh_token_expires_at)
      access_token
    end
  end
end
