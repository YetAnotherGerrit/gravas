require "rails_helper"

RSpec.describe BoardFilter do
  let(:project) { create(:project) }
  let(:repo_a) { create(:repository) }
  let(:repo_b) { create(:repository) }
  let!(:bug) { create(:issue, repository: repo_a, labels: %w[bug], milestone: "v1", assignees: %w[alice], issue_type: "Bug") }
  let!(:bug_p1) { create(:issue, repository: repo_a, labels: %w[bug p1], assignees: []) }
  let!(:feature) { create(:issue, repository: repo_b, labels: %w[feature], milestone: "v2", assignees: %w[bob]) }
  let!(:wontfix) { create(:issue, repository: repo_b, labels: %w[bug wontfix]) }
  let!(:closed) { create(:issue, repository: repo_a, labels: %w[bug], state: "closed") }
  let!(:foreign) { create(:issue, labels: %w[bug]) } # repository not in the project

  before do
    project.project_repositories.create!(repository: repo_a)
    project.project_repositories.create!(repository: repo_b)
  end

  def matches(filter) = described_class.new(filter, project:).scope.to_a

  it "defaults to all open issues of the project's repositories" do
    expect(matches({})).to contain_exactly(bug, bug_p1, feature, wontfix)
  end

  it "includes labels with any/all and excludes labels" do
    expect(matches(labels: { include: %w[bug p1], match: "any" })).to contain_exactly(bug, bug_p1, wontfix)
    expect(matches(labels: { include: %w[bug p1], match: "all" })).to contain_exactly(bug_p1)
    expect(matches(labels: { include: %w[bug], exclude: %w[wontfix p1] })).to contain_exactly(bug)
  end

  it "filters by milestone, including 'no milestone'" do
    expect(matches(milestones: [ "v1" ])).to contain_exactly(bug)
    expect(matches(milestones: [ "v2", "" ])).to contain_exactly(feature, bug_p1, wontfix)
  end

  it "filters by assignee, including 'unassigned'" do
    expect(matches(assignees: [ "bob" ])).to contain_exactly(feature)
    expect(matches(assignees: [ "" ])).to contain_exactly(bug_p1, wontfix)
  end

  it "filters by issue type, state and repository" do
    expect(matches(issue_types: [ "Bug" ])).to contain_exactly(bug)
    expect(matches(states: %w[open closed], labels: { include: %w[bug] }, repository_ids: [ repo_a.id ]))
      .to contain_exactly(bug, bug_p1, closed)
  end

  it "normalizes junk input" do
    normalized = described_class.normalize("labels" => { "include" => [ " bug ", "bug", 3 ], "match" => "weird" },
      "repository_ids" => [ "1", "x", -2 ], "milestones" => [ "", " v1 " ])
    expect(normalized).to include("labels" => { "include" => %w[bug 3], "match" => "any", "exclude" => [] },
      "repository_ids" => [ 1 ], "milestones" => [ "", "v1" ], "states" => [ "open" ])
  end

  it "reports invalid states and foreign repositories" do
    errors = described_class.new({ states: %w[merged], repository_ids: [ foreign.repository_id ] }, project:).errors
    expect(errors.join).to include("states", "repository_ids")
  end
end

RSpec.describe BoardMaterializer do
  let(:project) { create(:project) }
  let(:repo) { create(:repository) }
  let!(:a) { create(:issue, repository: repo, labels: %w[bug]) }
  let!(:b) { create(:issue, repository: repo, labels: %w[bug]) }
  let!(:c) { create(:issue, repository: repo, labels: %w[feature]) }
  let(:board) { create(:board, project:, filter: { labels: { include: %w[bug] } }) }

  before { project.project_repositories.create!(repository: repo) }

  it "materializes matching issues and applies only the difference" do
    expect(described_class.new(board).call).to eq(added: 2, removed: 0, total: 2)
    expect(board.issues).to contain_exactly(a, b)

    b.update!(labels: %w[feature])
    c.update!(labels: %w[bug])
    expect(described_class.new(board).call).to eq(added: 1, removed: 1, total: 2)
    expect(board.reload.issues).to contain_exactly(a, c)
    expect(board.issues_count).to eq(2)
  end

  it "leaves excluded issues out" do
    board.exclusions.create!(issue: a)
    described_class.new(board).call
    expect(board.issues).to contain_exactly(b)
  end
end
