module Forge
  module Gitlab
    module Mapper
      module_function

      # GitLab REST issue (requested with with_labels_details=true) -> IssueData.
      # Confidential issues are skipped: Gravas would show them to voters.
      def issue(hash)
        Forge::IssueData.new(
          forge_issue_id: hash.fetch("id").to_s,
          number: hash.fetch("iid"),
          title: hash.fetch("title").to_s,
          body_md: hash["description"],
          labels: Array(hash["labels"]).map { |l| l.is_a?(Hash) ? { name: l["name"], color: l["color"] } : { name: l.to_s, color: nil } },
          issue_type: hash["issue_type"],
          issue_type_color: nil, # GitLab types have no color
          milestone: hash.dig("milestone", "title"),
          state: hash["state"] == "closed" ? "closed" : "open",
          assignees: Array(hash["assignees"]).map { it["username"] }.compact,
          author: hash.dig("author", "username"),
          reactions: hash["upvotes"].to_i,
          html_url: hash.fetch("web_url"),
          created_at: hash["created_at"],
          updated_at: hash["updated_at"],
          closed_at: hash["closed_at"],
          skip: hash["confidential"] == true
        )
      end
    end
  end
end
