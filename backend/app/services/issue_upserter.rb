# Writes Forge::IssueData into the issue cache of one repository.
class IssueUpserter
  BATCH = 500

  def initialize(repository)
    @repository = repository
  end

  # Returns the number of issues inserted or changed. Older data never
  # overwrites newer data (webhook and poll may race).
  def upsert(issue_data)
    changed = 0
    Array(issue_data).each_slice(BATCH) do |batch|
      existing = @repository.issues.where(forge_issue_id: batch.map(&:forge_issue_id))
        .pluck(:forge_issue_id, :forge_updated_at).to_h
      rows = batch.filter_map do |data|
        updated_at = parse(data.updated_at)
        known = existing[data.forge_issue_id]
        next if known && updated_at && known > updated_at
        next if data.skip && !existing.key?(data.forge_issue_id) # never cached: nothing to hide
        row_for(data, updated_at)
      end
      next if rows.empty?

      Issue.upsert_all(rows, unique_by: %i[repository_id forge_issue_id], record_timestamps: true)
      changed += rows.size
    end
    changed
  end

  # Full sync: cached issues the forge no longer lists were deleted or moved.
  def mark_missing_as_deleted(seen_forge_ids)
    @repository.issues.where.not(state: "deleted").where.not(forge_issue_id: seen_forge_ids)
      .update_all(state: "deleted", updated_at: Time.current)
  end

  def mark_deleted(forge_issue_id)
    @repository.issues.where(forge_issue_id: forge_issue_id.to_s).update_all(state: "deleted", updated_at: Time.current)
  end

  private

  def row_for(data, updated_at)
    labels = data.labels.select { it[:name].present? }
    {
      repository_id: @repository.id,
      forge_issue_id: data.forge_issue_id,
      number: data.number,
      title: data.title.first(1000),
      body_md: data.body_md,
      body_html: MarkdownRenderer.render(data.body_md),
      labels: labels.map { it[:name] },
      label_colors: labels.to_h { [ it[:name], it[:color] ] }.compact,
      issue_type: data.issue_type,
      issue_type_color: data.issue_type_color,
      milestone: data.milestone,
      state: data.skip ? "deleted" : data.state, # e.g. made confidential: hide it
      assignees: data.assignees,
      author: data.author,
      reactions: data.reactions,
      html_url: data.html_url,
      forge_created_at: parse(data.created_at),
      forge_updated_at: updated_at,
      closed_at: parse(data.closed_at)
    }
  end

  def parse(value)
    value.is_a?(String) ? Time.zone.parse(value) : value
  end
end
