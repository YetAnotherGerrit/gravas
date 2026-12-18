module Forge
  module Github
    module Mapper
      module_function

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
    end
  end
end
