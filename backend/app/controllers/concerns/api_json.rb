# JSON shapes shared by API controllers. Secrets are never serialized; the admin
# view only learns whether they are set.
module ApiJson
  private

  def user_json(user, identities: true)
    json = { id: user.id, name: user.display_name, avatar_url: user.avatar_url,
             instance_admin: user.instance_admin, last_login_at: user.last_login_at, created_at: user.created_at }
    json[:identities] = user.identities.includes(:forge_instance).order(:id).map { identity_json(it) } if identities
    json
  end

  def identity_json(identity)
    { id: identity.id, forge_instance_id: identity.forge_instance_id, forge: identity.forge_instance.host,
      kind: identity.forge_instance.kind, login: identity.login, name: identity.name,
      avatar_url: identity.avatar_url, account_created_at: identity.account_created_at }
  end

  def forge_json(forge)
    { id: forge.id, kind: forge.kind, name: forge.name, base_url: forge.base_url, host: forge.host }
  end

  def forge_admin_json(forge)
    forge_json(forge).merge(
      enabled: forge.enabled, api_url: forge.api_url, client_id: forge.client_id, scopes: forge.scopes,
      app_id: forge.app_id, app_slug: forge.app_slug,
      client_secret_set: forge.client_secret.present?, private_key_set: forge.private_key.present?,
      webhook_secret_set: forge.webhook_secret.present?,
      identities_count: forge.identities.size, created_at: forge.created_at
    )
  end

  def oauth_callback_url
    "#{request.base_url}/auth/callback"
  end
end
