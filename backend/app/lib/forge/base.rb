module Forge
  # Adapter interface over one forge instance. Later milestones add roles and
  # write-back.
  class Base
    MAX_PAGES = 200

    attr_reader :instance

    def initialize(instance)
      @instance = instance
    end

    # --- Login (see AuthController) -----------------------------------------

    def authorize_url(redirect_uri:, state:, code_challenge: nil, extra_scopes: []) = raise(NotImplementedError)
    def exchange_code(code:, redirect_uri:, code_verifier: nil) = raise(NotImplementedError)
    def refresh_token(refresh_token) = raise(NotImplementedError)
    def fetch_profile(access_token) = raise(NotImplementedError)
    def pkce? = false

    # --- Repositories ------------------------------------------------------

    # Repositories the identity can see, as RepoInfo (with `admin` set).
    def list_repositories(identity, query: nil) = raise(NotImplementedError)

    # One repository from the identity's point of view (RepoInfo, `admin` set).
    def fetch_repository(identity, full_path) = raise(NotImplementedError)

    # Called when a repository is connected (GitHub: find the app installation).
    def prepare_repository(repository) = nil

    # --- Issues ------------------------------------------------------------

    # Issues updated since `since` (all when nil), oldest update first.
    def list_issues(repository, since: nil, etag: nil) = raise(NotImplementedError)
    def fetch_issue(repository, number) = raise(NotImplementedError)

    # --- Webhooks ------------------------------------------------------------

    # Whether Gravas can create the repository webhook itself.
    def manages_webhooks?(_identity = nil) = false

    # The identity's permission on the repository, normalized to one of
    # RepositoryPermission::ROLES ("none" when the forge says no access).
    def repository_role(repository, identity) = raise(NotImplementedError)

    # --- Write-back --------------------------------------------------------

    # What Gravas can write to the repository's issues:
    # { labels: bool, fields: bool, reason: nil or an error code }.
    def writeback_support(_repository) = { labels: false, fields: false, reason: "unsupported" }

    # Creates the label in the repository unless it exists.
    def ensure_label(repository, name, color) = raise(NotImplementedError)
    def add_issue_label(repository, number, name) = raise(NotImplementedError)
    def remove_issue_label(repository, number, name) = raise(NotImplementedError)

    # Number issue fields available to the repository's issues: name => id.
    def number_fields(_repository) = {}
    # Forge ids of the given issues, for field writes: number => id.
    def issue_node_ids(repository, numbers) = raise(NotImplementedError)
    # Sets (number) or clears (nil) field values: { field_id => value }.
    def set_issue_fields(repository, node_id, values) = raise(NotImplementedError)

    private

    def http(base_url, headers = {})
      Faraday.new(url: base_url, headers: { "User-Agent" => "Gravas", "Accept" => "application/json" }.merge(headers)) do |f|
        f.request :url_encoded
        f.response :json, content_type: /\bjson$/
        f.options.open_timeout = 5
        f.options.timeout = 20
      end
    end

    # Performs a request and returns the Faraday response, raising Forge errors.
    def call(method, conn, path, params = {}, headers = {})
      response = conn.public_send(method, path, params, headers)
      check!(response, path)
      response
    rescue Faraday::Error => e
      raise RequestError, "#{instance.host} unreachable: #{e.message}"
    end

    def check!(response, path)
      return if response.success? || response.status == 304

      body = response.body
      if body.is_a?(Hash) && body["error"].is_a?(String) && response.status < 500
        raise OAuthError.new(body["error_description"] || body["error"], code: body["error"])
      end
      if rate_limited?(response)
        raise RateLimited.new("#{instance.host} rate limit reached", reset_at: rate_limit_reset(response))
      end
      raise NotAccessible.new("#{instance.host}: #{path} not accessible (#{response.status})", status: response.status) if [ 401, 403, 404, 410 ].include?(response.status)
      raise RequestError.new("#{instance.host} answered #{response.status} for #{path}", status: response.status)
    end

    def rate_limited?(response)
      response.status == 429 || (response.status == 403 && response.headers["x-ratelimit-remaining"] == "0")
    end

    def rate_limit_reset(response)
      if (reset = response.headers["x-ratelimit-reset"] || response.headers["ratelimit-reset"]).present?
        Time.zone.at(reset.to_i)
      elsif (retry_after = response.headers["retry-after"]).present?
        retry_after.to_i.seconds.from_now
      else
        1.minute.from_now
      end
    end

    # JSON body of a successful request.
    def request(method, conn, path, params = {}, headers = {})
      body = call(method, conn, path, params, headers).body
      raise RequestError, "#{instance.host}: unexpected response for #{path}" unless body.is_a?(Hash) || body.is_a?(Array)
      body
    end

    # Follows `Link: <...>; rel="next"` pagination, yielding each page's items.
    def each_page(conn, path, params, headers)
      url = path
      MAX_PAGES.times do
        response = call(:get, conn, url, params, headers)
        yield response
        url = next_link(response.headers["link"])
        break unless url
        params = {} # the next link carries the query
      end
    end

    def next_link(header)
      header.to_s.split(",").each do |part|
        url, rel = part.split(";", 2)
        return url.strip.delete_prefix("<").delete_suffix(">") if rel.to_s.include?('rel="next"')
      end
      nil
    end

    def token_from(body)
      raise OAuthError.new(body["error_description"] || body["error"], code: body["error"]) if body["error"]
      raise OAuthError, "no access token in response" if body["access_token"].blank?

      now = Time.current
      Token.new(
        access_token: body["access_token"],
        refresh_token: body["refresh_token"].presence,
        expires_at: body["expires_in"].present? ? now + body["expires_in"].to_i : nil,
        refresh_token_expires_at: body["refresh_token_expires_in"].present? ? now + body["refresh_token_expires_in"].to_i : nil,
        scopes: body["scope"].presence
      )
    end

    def bearer(token)
      { "Authorization" => "Bearer #{token}" }
    end

    def parse_time(value)
      Time.zone.parse(value.to_s) if value.present?
    end
  end
end
