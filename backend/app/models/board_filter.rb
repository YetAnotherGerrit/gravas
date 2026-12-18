# The filter that selects a board's issues. Stored as JSON on the board:
#
#   {
#     "repository_ids": [],                                    # empty: all project repositories
#     "labels": { "include": [], "match": "any", "exclude": [] }, # match: any | all
#     "issue_types": [],
#     "milestones": [],                                        # "" = no milestone
#     "assignees": [],                                         # "" = unassigned
#     "states": ["open"]
#   }
#
# Empty lists mean "no restriction".
class BoardFilter
  MATCH_MODES = %w[any all].freeze
  STATES = %w[open closed].freeze
  MAX_VALUES = 100

  def self.normalize(raw)
    raw = (raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h : raw.to_h).deep_stringify_keys
    labels = raw["labels"].is_a?(Hash) ? raw["labels"] : {}
    {
      "repository_ids" => Array(raw["repository_ids"]).map(&:to_i).select(&:positive?).uniq.first(MAX_VALUES),
      "labels" => {
        "include" => strings(labels["include"]),
        "match" => MATCH_MODES.include?(labels["match"]) ? labels["match"] : "any",
        "exclude" => strings(labels["exclude"])
      },
      "issue_types" => strings(raw["issue_types"]),
      "milestones" => strings(raw["milestones"], allow_blank: true),
      "assignees" => strings(raw["assignees"], allow_blank: true),
      "states" => raw.key?("states") ? strings(raw["states"]) : [ "open" ]
    }
  end

  def self.strings(values, allow_blank: false)
    Array(values).map { |v| v.to_s.strip.first(255) }.reject { |v| v.empty? && !allow_blank }.uniq.first(MAX_VALUES)
  end

  attr_reader :filter, :project

  def initialize(filter, project:)
    @filter = self.class.normalize(filter)
    @project = project
  end

  def errors
    messages = []
    messages << "states must be open and/or closed" if filter["states"].empty? || (filter["states"] - STATES).any?
    if project && filter["repository_ids"].any?
      unknown = filter["repository_ids"] - project.project_repositories.pluck(:repository_id)
      messages << "repository_ids are not part of the project: #{unknown.join(', ')}" if unknown.any?
    end
    messages
  end

  # Issues of the project matching the filter (exclusions not applied).
  def scope
    repo_ids = project.project_repositories.select(:repository_id)
    issues = Issue.where(repository_id: repo_ids).where(state: filter["states"])
    issues = issues.where(repository_id: filter["repository_ids"]) if filter["repository_ids"].any?

    labels = filter["labels"]
    if labels["include"].any?
      issues = if labels["match"] == "all"
        issues.where("issues.labels @> ?::jsonb", labels["include"].to_json)
      else
        issues.where("issues.labels ?| ARRAY[:labels]::text[]", labels: labels["include"])
      end
    end
    issues = issues.where.not("issues.labels ?| ARRAY[:labels]::text[]", labels: labels["exclude"]) if labels["exclude"].any?
    issues = issues.where(issue_type: filter["issue_types"]) if filter["issue_types"].any?
    issues = with_blank_option(issues, "milestones") { |names| Issue.where(milestone: names) }
    with_blank_option(issues, "assignees") { |logins| Issue.where("issues.assignees ?| ARRAY[:logins]::text[]", logins:) }
  end

  private

  # "" in the list stands for "none" (no milestone, unassigned).
  def with_blank_option(issues, key)
    values = filter[key]
    return issues if values.empty?

    named = values.reject(&:empty?)
    none = key == "milestones" ? Issue.where(milestone: nil) : Issue.where("issues.assignees = '[]'::jsonb")
    condition = named.any? ? yield(named) : nil
    condition = values.include?("") ? (condition ? condition.or(none) : none) : condition
    issues.merge(condition)
  end
end
