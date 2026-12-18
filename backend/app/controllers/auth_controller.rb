# Browser redirects of the forge OAuth flows. Errors go back to the SPA as
# /login?error=<code> (or /setup?error=<code>), never as raw responses.
class AuthController < ApplicationController
  include ApiJson

  STATE_TTL = 15.minutes

  rescue_from ActionController::InvalidAuthenticityToken do
    redirect_to "/login?error=invalid_csrf_token"
  end

  # POST /auth/:forge_instance_id   (form post from the SPA, CSRF-protected)
  #   link=1        attach the account to the logged-in user
  #   return_to=/x  SPA path to return to
  #   scope=api     (GitLab, with link=1) also ask for write access, used by
  #                 project admins so Gravas can create webhooks
  def start
    forge = ForgeInstance.enabled.find_by(id: params[:forge_instance_id])
    return redirect_to("/login?error=unknown_forge") unless forge

    adapter = forge.adapter
    state = SecureRandom.urlsafe_base64(32)
    verifier = SecureRandom.urlsafe_base64(48) if adapter.pkce?
    session[:oauth] = {
      "state" => state, "forge_instance_id" => forge.id, "verifier" => verifier,
      "link" => current_user.present? && params[:link].present?,
      "return_to" => safe_return_to(params[:return_to]), "started_at" => Time.current.to_i
    }

    challenge = verifier && Base64.urlsafe_encode64(OpenSSL::Digest::SHA256.digest(verifier), padding: false)
    extra_scopes = current_user && params[:scope] == "api" && forge.gitlab? ? [ "api" ] : []
    redirect_to adapter.authorize_url(redirect_uri: oauth_callback_url, state:, code_challenge: challenge, extra_scopes:),
      allow_other_host: true
  end

  # GET /auth/callback?code=...&state=...
  def callback
    flow = session.delete(:oauth)
    return fail_login(:invalid_state) unless valid_state?(flow)
    return fail_login(params[:error] == "access_denied" ? :access_denied : :forge_error) if params[:error].present?

    forge = ForgeInstance.enabled.find_by(id: flow["forge_instance_id"])
    return fail_login(:unknown_forge) unless forge

    adapter = forge.adapter
    token = adapter.exchange_code(code: params.require(:code), redirect_uri: oauth_callback_url, code_verifier: flow["verifier"])
    profile = adapter.fetch_profile(token.access_token)

    user = SignIn.new(
      forge_instance: forge, profile:, token:, current_user:, link: flow["link"],
      setup_authorized: setup_authorized?, ip: request.remote_ip
    ).call
    log_in(user)

    redirect_to(flow["link"] ? "/account?linked=#{forge.id}" : flow["return_to"])
  rescue SignIn::Error => e
    fail_login(e.code, link: flow && flow["link"])
  rescue Forge::Error => e
    Rails.logger.warn("OAuth login via forge #{flow && flow['forge_instance_id']} failed: #{e.class}: #{e.message}")
    fail_login(:forge_error)
  end

  # GET /auth/setup/github/callback?code=...&state=...  (GitHub App manifest flow)
  def github_manifest_callback
    expected = session.delete(:github_manifest_state)
    unless expected.present? && params[:state].present? && ActiveSupport::SecurityUtils.secure_compare(expected, params[:state].to_s)
      return redirect_to("/setup?error=invalid_state")
    end
    unless setup_authorized? || current_user&.instance_admin?
      return redirect_to("/setup?error=forbidden")
    end

    app = Forge::Github::AppManifest.convert(params.require(:code))
    forge = ForgeInstance.find_or_initialize_by(base_url: Forge::Github::AppManifest::GITHUB_URL)
    created = forge.new_record?
    forge.update!(
      kind: "github", name: forge.name.presence || "GitHub", enabled: true, api_url: nil,
      client_id: app.fetch("client_id"), client_secret: app.fetch("client_secret"),
      app_id: app.fetch("id"), app_slug: app["slug"], private_key: app.fetch("pem"),
      webhook_secret: app["webhook_secret"]
    )
    AuditEvent.record!(created ? "forge.created" : "forge.updated", actor: current_user, subject: forge,
      ip: request.remote_ip, host: forge.host, kind: "github", via: "manifest", app_slug: forge.app_slug)
    redirect_to "/setup?github=created"
  rescue Forge::Error, KeyError, ActiveRecord::RecordInvalid => e
    Rails.logger.warn("GitHub App manifest conversion failed: #{e.class}: #{e.message}")
    redirect_to "/setup?error=github_manifest_failed"
  end

  private

  def valid_state?(flow)
    flow.is_a?(Hash) && params[:state].present? &&
      Time.current.to_i - flow["started_at"].to_i < STATE_TTL &&
      ActiveSupport::SecurityUtils.secure_compare(flow["state"].to_s, params[:state].to_s)
  end

  def fail_login(code, link: false)
    redirect_to(link ? "/account?error=#{code}" : "/login?error=#{code}")
  end

  # Only same-origin SPA paths ("/x", not "//evil" or "/\evil").
  def safe_return_to(path)
    path = path.to_s
    path.match?(%r{\A/(?![/\\])}) ? path : "/"
  end
end
