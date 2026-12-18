# Issue Markdown -> safe HTML for the vote screen. CommonMark/GFM rendering
# drops raw HTML; the allowlist sanitizer is a second line of defence.
module MarkdownRenderer
  MAX_SOURCE = 65_536

  TAGS = %w[p br hr h1 h2 h3 h4 h5 h6 strong em del s code pre blockquote ul ol li a img table thead tbody tr th td
            input details summary sup sub].freeze
  ATTRIBUTES = %w[href src alt title type checked disabled align start].freeze

  OPTIONS = {
    parse: { smart: false },
    render: { unsafe: false, hardbreaks: false, escape: true },
    extension: { strikethrough: true, table: true, autolink: true, tasklist: true, tagfilter: true, footnotes: false }
  }.freeze

  def self.render(markdown)
    return nil if markdown.blank?

    html = Commonmarker.to_html(markdown.to_s.first(MAX_SOURCE), options: OPTIONS, plugins: { syntax_highlighter: nil })
    sanitized = Rails::HTML5::SafeListSanitizer.new.sanitize(html, tags: TAGS, attributes: ATTRIBUTES)
    harden_links(sanitized)
  end

  # External links open in a new tab without referrer; images load lazily
  # without leaking the Gravas URL.
  def self.harden_links(html)
    fragment = Nokogiri::HTML5.fragment(html)
    fragment.css("a[href]").each do |a|
      href = a["href"].to_s
      next a.remove_attribute("href") unless href.start_with?("https://", "http://", "#", "mailto:")
      a["rel"] = "nofollow noopener noreferrer"
      a["target"] = "_blank" unless href.start_with?("#")
    end
    fragment.css("img").each do |img|
      next img.remove unless img["src"].to_s.start_with?("https://")
      img["loading"] = "lazy"
      img["referrerpolicy"] = "no-referrer"
    end
    fragment.css("input").each { |i| i.remove unless i["type"] == "checkbox" }
    fragment.to_html
  end
end
