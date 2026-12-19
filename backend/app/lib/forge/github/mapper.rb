module Forge
  module Github
    module Mapper
      module_function

      # GitHub names issue type colors; these are its Primer equivalents.
      TYPE_COLORS = {
        "gray" => "#6e7781", "blue" => "#0969da", "green" => "#1a7f37", "yellow" => "#9a6700",
        "orange" => "#bc4c00", "red" => "#d1242f", "pink" => "#bf3989", "purple" => "#8250df"
      }.freeze

      # GitHub REST issue (also the `issue` of webhook payloads) -> IssueData.
      # Pull requests come through the issues API too; they are skipped.
      def issue(hash)
        Forge::IssueData.new(
          forge_issue_id: hash.fetch("id").to_s,
          number: hash.fetch("number"),
          title: hash.fetch("title").to_s,
          body_md: hash["body"],
          labels: Array(hash["labels"]).map { |l| { name: l["name"], color: l["color"].present? ? "##{l['color']}" : nil } },
          issue_type: hash.dig("type", "name"),
          issue_type_color: type_color(hash.dig("type", "color")),
          milestone: hash.dig("milestone", "title"),
          state: hash["state"] == "closed" ? "closed" : "open",
          assignees: Array(hash["assignees"]).map { it["login"] }.compact,
          author: hash.dig("user", "login"),
          reactions: hash.dig("reactions", "+1").to_i,
          html_url: hash.fetch("html_url"),
          created_at: hash["created_at"],
          updated_at: hash["updated_at"],
          closed_at: hash["closed_at"],
          skip: hash.key?("pull_request")
        )
      end

      def type_color(value)
        return nil if value.blank?
        return value.downcase if value.match?(/\A#[0-9a-f]{6}\z/i)

        TYPE_COLORS[value.to_s.downcase]
      end
    end
  end
end
