# Turns a completed forge OAuth login into a Gravas user: finds or creates the
# user, links the identity, stores the tokens and promotes instance admins.
class SignIn
  class Error < StandardError
    attr_reader :code

    def initialize(code)
      super(code.to_s)
      @code = code
    end
  end

  # link:            attach the identity to current_user instead of logging in
  # setup_authorized: this browser unlocked the setup wizard; the first login
  #                   from it becomes instance admin when none exists yet
  def initialize(forge_instance:, profile:, token:, current_user: nil, link: false, setup_authorized: false, ip: nil)
    @forge_instance = forge_instance
    @profile = profile
    @token = token
    @current_user = current_user
    @link = link && current_user.present?
    @setup_authorized = setup_authorized
    @ip = ip
  end

  def call
    user = sign_in!
    RoleSyncJob.perform_later(user.id)
    user
  end

  private

  def sign_in!
    ApplicationRecord.transaction do
      identity = Identity.lock.find_by(forge_instance: @forge_instance, forge_uid: @profile.uid)
      user = resolve_user(identity)
      raise Error, :account_disabled if user.anonymized_at?

      created_identity = identity.nil?
      identity ||= user.identities.build(forge_instance: @forge_instance, forge_uid: @profile.uid)
      identity.update!(identity_attributes)

      user.name = @profile.name if user.name.blank?
      user.avatar_url = @profile.avatar_url if user.avatar_url.blank?
      user.last_login_at = Time.current unless @link
      user.save!

      record(created_identity && @link ? "identity.linked" : "user.login", user, identity)
      promote_admin(user, identity)
      user
    end
  end


  def resolve_user(identity)
    if @link
      raise Error, :identity_taken if identity && identity.user_id != @current_user.id
      @current_user
    elsif identity
      identity.user
    else
      User.create!(name: @profile.name, avatar_url: @profile.avatar_url).tap do |user|
        record("user.created", user, nil)
      end
    end
  end

  def identity_attributes
    {
      login: @profile.login,
      name: @profile.name,
      avatar_url: @profile.avatar_url,
      account_created_at: @profile.account_created_at,
      access_token: @token.access_token,
      refresh_token: @token.refresh_token,
      token_expires_at: @token.expires_at,
      refresh_token_expires_at: @token.refresh_token_expires_at,
      scopes: @token.scopes,
      last_login_at: Time.current
    }
  end

  def promote_admin(user, identity)
    return if user.instance_admin?

    reason =
      if InstanceAdmins.configured.include?(identity.handle.downcase)
        "env"
      elsif @setup_authorized && InstanceAdmins.configured.empty? && !User.instance_admins.exists?
        "setup"
      end
    return unless reason

    user.update!(instance_admin: true)
    record("admin.granted", user, user, reason:)
  end

  def record(action, user, subject, **data)
    AuditEvent.record!(action, actor: user, subject:, ip: @ip,
      forge: @forge_instance.host, login: @profile.login, **data)
  end
end
