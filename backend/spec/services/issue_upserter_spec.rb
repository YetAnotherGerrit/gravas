require "rails_helper"

RSpec.describe IssueUpserter do
  let(:repository) { create(:repository) }
  let(:upserter) { described_class.new(repository) }

  def data(**attrs) = Forge::Github::Mapper.issue(gh_issue(**attrs))

  it "inserts issues with rendered bodies and label colors" do
    expect(upserter.upsert([ data(id: 1, labels: %w[bug p1]) ])).to eq(1)
    issue = repository.issues.sole
    expect(issue).to have_attributes(number: 1, labels: %w[bug p1], label_colors: { "bug" => "#d73a4a", "p1" => "#d73a4a" },
      reactions: 2, author: "reporter", state: "open")
    expect(issue.body_html).to include("<strong>1</strong>")
  end

  it "updates changed issues but never overwrites newer data with older" do
    upserter.upsert([ data(id: 1, title: "new", updated_at: "2026-02-01T00:00:00Z") ])
    upserter.upsert([ data(id: 1, title: "stale", updated_at: "2026-01-01T00:00:00Z") ])
    expect(repository.issues.sole.title).to eq("new")
    upserter.upsert([ data(id: 1, title: "newer", updated_at: "2026-03-01T00:00:00Z") ])
    expect(repository.issues.sole.title).to eq("newer")
  end

  it "ignores pull requests and hides cached issues that must be skipped" do
    upserter.upsert([ data(id: 1, pull_request: {}) ])
    expect(repository.issues).to be_empty

    upserter.upsert([ data(id: 2) ])
    upserter.upsert([ data(id: 2, pull_request: {}, updated_at: "2026-05-01T00:00:00Z") ])
    expect(repository.issues.sole.state).to eq("deleted")
  end

  it "marks issues the forge no longer lists as deleted" do
    upserter.upsert([ data(id: 1), data(id: 2) ])
    expect(upserter.mark_missing_as_deleted([ "1" ])).to eq(1)
    expect(repository.issues.order(:number).pluck(:state)).to eq(%w[open deleted])
  end
end
