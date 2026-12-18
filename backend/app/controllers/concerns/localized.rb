# Runs each request in the locale the client asked for: ?locale= first, then
# Accept-Language, then the default. Only available locales are accepted.
module Localized
  extend ActiveSupport::Concern

  included do
    around_action :switch_locale
  end

  private

  def switch_locale(&action)
    I18n.with_locale(requested_locale, &action)
  end

  def requested_locale
    available = I18n.available_locales.map(&:to_s)
    candidates = [ params[:locale], *accept_language_locales ].compact
    match = candidates.map { |c| c.to_s.downcase.split(/[-_]/).first }.find { |c| available.include?(c) }
    match || I18n.default_locale
  end

  # "de-DE,de;q=0.9,en;q=0.8" -> ["de-DE", "de", "en"], highest quality first.
  def accept_language_locales
    request.headers["Accept-Language"].to_s.split(",").filter_map do |part|
      tag, *opts = part.strip.split(";")
      next if tag.blank? || tag == "*"
      q = opts.find { |o| o.strip.start_with?("q=") }&.split("=", 2)&.last.to_f
      [ tag.strip, q.nil? ? 1.0 : q ]
    end.sort_by { |(_, q)| -q }.map(&:first)
  end
end
