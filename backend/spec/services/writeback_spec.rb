require "rails_helper"

RSpec.describe Writeback do
  include ActiveJob::TestHelper

  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository, forge_instance: forge, forge_repo_id: "555", full_path: "acme/app") }
  let!(:issues) { (1..3).map { create(:issue, repository:, number: it) } }
  let(:board) { create(:board, project:, name: "Bugs") }
  let(:api) { "https://api.github.com/repositories/555" }
  let(:graphql) { [] }
  let(:fields) { { "Gravas" => "IFN_rating" } }

  before do
    project.repositories << repository
    BoardMaterializer.new(board).call
    stub_installation_token
    stub_request(:post, "#{api}/labels").to_return(status: 201, headers: json_headers, body: "{}")
    stub_request(:post, %r{#{api}/issues/\d+/labels}).to_return(status: 200, headers: json_headers, body: "[]")
    stub_request(:delete, %r{#{api}/issues/\d+/labels/.+}).to_return(status: 200, headers: json_headers, body: "[]")
    stub_request(:post, "https://api.github.com/graphql").to_return do |request|
      body = JSON.parse(request.body)
      graphql << body
      data = if body["query"].include?("issueFields(first")
        { repository: { issueFields: { nodes: fields.map { |name, id| { __typename: "IssueFieldNumber", id:, name: } } } } }
      elsif body["query"].include?("mutation")
        { setIssueFieldValue: { clientMutationId: nil } }
      else
        { repository: body["query"].scan(/i(\d+): issue/).flatten.to_h { [ "i#{it}", { id: "NODE_#{it}" } ] } }
      end
      { status: 200, headers: json_headers, body: { data: }.to_json }
    end
  end

  # Ranks issues in the given order (best first).
  def rank!(*ordered)
    snapshot = board.rating_snapshots.create!(algorithm: "elo", computed_at: Time.current)
    ordered.each_with_index do |issue, index|
      snapshot.ratings.create!(issue:, rank: index + 1, score: 1600.4 - (index * 50), uncertainty: 100)
    end
    board.update!(live_snapshot: snapshot)
  end

  def configure!(**writeback)
    board.update!(writeback: { enabled: true, cadence: "daily" }.merge(writeback))
  end

  def label_requests(method, pattern = %r{#{api}/issues/(\d+)/labels})
    WebMock::RequestRegistry.instance.requested_signatures.hash.keys
      .select { it.method == method && it.uri.to_s.match?(pattern) }
  end

  it "labels issues with their best bucket and later moves labels as ranks change" do
    configure!(labels: [ { top: 3, name: "Bugs: top 3" }, { top: 1, name: "Bugs: top 1" } ])
    a, b, c = issues
    rank!(a, b, c)
    described_class.new(board).run

    expect(a_request(:post, "#{api}/labels").with(body: { name: "Bugs: top 1", color: "b60205" })).to have_been_made.once
    expect(a_request(:post, "#{api}/issues/1/labels").with(body: { labels: [ "Bugs: top 1" ] })).to have_been_made.once
    expect(a_request(:post, "#{api}/issues/3/labels").with(body: { labels: [ "Bugs: top 3" ] })).to have_been_made.once
    expect(board.writeback_states.pluck(:issue_id, :label).sort).to eq(
      [ [ a.id, "Bugs: top 1" ], [ b.id, "Bugs: top 3" ], [ c.id, "Bugs: top 3" ] ]
    )
    expect(board.reload.writeback_ran_at).to be_present
    expect(board.writeback_error).to be_nil

    WebMock::RequestRegistry.instance.reset!
    described_class.new(board).run # nothing changed: nothing sent
    expect(label_requests(:post)).to be_empty

    rank!(b, a, c)
    described_class.new(board).run
    expect(a_request(:post, "#{api}/issues/2/labels").with(body: { labels: [ "Bugs: top 1" ] })).to have_been_made
    expect(a_request(:delete, "#{api}/issues/2/labels/Bugs%3A%20top%203")).to have_been_made
    expect(a_request(:post, "#{api}/issues/1/labels").with(body: { labels: [ "Bugs: top 3" ] })).to have_been_made
    expect(a_request(:delete, "#{api}/issues/1/labels/Bugs%3A%20top%201")).to have_been_made
    expect(label_requests(:post, %r{issues/3/labels})).to be_empty
  end

  it "writes rank and rating into issue fields and reports missing fields" do
    configure!(rank_field: "Missing", rating_field: "Gravas")
    a, b, c = issues
    rank!(a, b, c)
    run = described_class.new(board).run

    mutations = graphql.select { it["query"].include?("mutation") }
    expect(mutations.map { it["variables"] }).to contain_exactly(
      { "issue" => "NODE_1", "fields" => [ { "fieldId" => "IFN_rating", "numberValue" => 1600 } ] },
      { "issue" => "NODE_2", "fields" => [ { "fieldId" => "IFN_rating", "numberValue" => 1550 } ] },
      { "issue" => "NODE_3", "fields" => [ { "fieldId" => "IFN_rating", "numberValue" => 1500 } ] }
    )
    expect(run.problems.uniq).to eq([ "acme/app: no number field “Missing”" ])
    expect(board.reload.writeback_error).to include("Missing")
    state = board.writeback_states.find_by(issue: a)
    expect(state).to have_attributes(rating_field: "Gravas", rating: 1600, rank_field: nil, node_id: "NODE_1")

    fields["Missing"] = "IFN_rank" # created on GitHub meanwhile
    graphql.clear
    described_class.new(board).run
    mutations = graphql.select { it["query"].include?("mutation") }
    expect(mutations.map { it.dig("variables", "fields") }).to all(match([ { "fieldId" => "IFN_rank", "numberValue" => an_instance_of(Integer) } ]))
    expect(graphql.none? { it["query"].include?("i1: issue") }).to be(true) # node ids are remembered
  end

  it "cleans up issues that left the board, and everything when turned off" do
    configure!(labels: [ { top: 10, name: "Bugs: top 10" } ], rating_field: "Gravas")
    a, b, c = issues
    rank!(a, b, c)
    described_class.new(board).run

    c.update!(state: "closed")
    graphql.clear
    described_class.new(board).run
    expect(a_request(:delete, "#{api}/issues/3/labels/Bugs%3A%20top%2010")).to have_been_made
    expect(graphql.map { it["variables"] }).to include("issue" => "NODE_3", "fields" => [ { "fieldId" => "IFN_rating", "delete" => true } ])
    expect(board.writeback_states.pluck(:issue_id)).to contain_exactly(a.id, b.id)

    board.update!(writeback: board.writeback.merge("enabled" => false))
    described_class.new(board).run
    expect(a_request(:delete, "#{api}/issues/1/labels/Bugs%3A%20top%2010")).to have_been_made
    expect(board.writeback_states).to be_empty
  end

  it "removes what a deleted board wrote" do
    configure!(labels: [ { top: 10, name: "Bugs: top 10" } ])
    rank!(*issues)
    described_class.new(board).run
    perform_enqueued_jobs { board.destroy! }
    issues.each { expect(a_request(:delete, "#{api}/issues/#{it.number}/labels/Bugs%3A%20top%2010")).to have_been_made }
  end

  describe "on GitLab" do
    let(:gitlab) { create(:forge_instance, :gitlab) }
    let(:gl_repo) { create(:repository, forge_instance: gitlab, forge_repo_id: "42", full_path: "g/p", installation_id: nil, connected_by: identity) }
    let(:gl_board) { create(:board, project: create(:project).tap { it.repositories << gl_repo }) }

    before do
      create(:issue, repository: gl_repo, number: 7)
      BoardMaterializer.new(gl_board).call
      gl_board.update!(writeback: { enabled: true, labels: [ { top: 5, name: "Top 5" } ] })
      snapshot = gl_board.rating_snapshots.create!(algorithm: "elo", computed_at: Time.current)
      snapshot.ratings.create!(issue: gl_repo.issues.sole, rank: 1, score: 1500, uncertainty: 100)
      gl_board.update!(live_snapshot: snapshot)
    end

    context "with write access" do
      let(:identity) { create(:identity, forge_instance: gitlab, access_token: "gl-tok", scopes: "read_user api") }

      it "adds labels through the issue update" do
        stub_request(:post, "https://gitlab.example.org/api/v4/projects/42/labels").to_return(status: 409, headers: json_headers, body: "{}")
        stub_request(:put, "https://gitlab.example.org/api/v4/projects/42/issues/7")
          .with(body: { add_labels: "Top 5" }).to_return(status: 200, headers: json_headers, body: "{}")
        described_class.new(gl_board).run
        expect(gl_board.writeback_states.sole.label).to eq("Top 5")
      end
    end

    context "without write access" do
      let(:identity) { create(:identity, forge_instance: gitlab, access_token: "gl-tok", scopes: "read_user read_api") }

      it "explains why nothing was written" do
        described_class.new(gl_board).run
        expect(gl_board.reload.writeback_error).to eq("g/p: labels can't be written (api_scope_required)")
        expect(gl_board.writeback_states).to be_empty
      end
    end
  end

  it "knows which boards are due" do
    configure!(labels: [ { top: 10, name: "A" } ], cadence: "daily")
    other = create(:board, project:, writeback: { enabled: true, cadence: "hourly", labels: [ { top: 5, name: "B" } ] })
    create(:board, project:)
    expect(described_class.due_boards).to contain_exactly(board, other)
    board.update_columns(writeback_ran_at: 2.hours.ago)
    other.update_columns(writeback_ran_at: 2.hours.ago)
    expect(described_class.due_boards).to eq([ other ])
  end
end

RSpec.describe WritebackConfig do
  let(:project) { create(:project) }

  def board_with(**writeback) = build(:board, project:, writeback:)

  it "normalizes and sorts buckets" do
    board = board_with(enabled: "1", labels: [ { top: "10", name: " Ten " }, { top: "3", name: "Three" }, { top: "", name: "" } ])
    board.validate
    expect(board.writeback).to eq("enabled" => true, "cadence" => "daily", "rank_field" => nil, "rating_field" => nil,
      "labels" => [ { "top" => 3, "name" => "Three" }, { "top" => 10, "name" => "Ten" } ])
    expect(board.writeback_config.label_for(2)).to eq("Three")
    expect(board.writeback_config.label_for(7)).to eq("Ten")
    expect(board.writeback_config.label_for(11)).to be_nil
  end

  it "validates buckets, names and fields" do
    expect(board_with(enabled: true)).not_to be_valid
    expect(board_with(labels: [ { top: 0, name: "x" } ])).not_to be_valid
    expect(board_with(labels: [ { top: 5, name: "a, b" } ])).not_to be_valid
    expect(board_with(labels: [ { top: 5, name: "x" * 51 } ])).not_to be_valid
    expect(board_with(labels: [ { top: 5, name: "A" }, { top: 6, name: "a" } ])).not_to be_valid
    expect(board_with(rank_field: "F", rating_field: "F")).not_to be_valid
    expect(board_with(cadence: "monthly")).not_to be_valid
    expect(board_with(enabled: true, rank_field: "Rank")).to be_valid
  end

  it "keeps labels and fields to one board of the project" do
    create(:board, project:, writeback: { labels: [ { top: 5, name: "Top" } ], rank_field: "Rank" })
    expect(board_with(labels: [ { top: 5, name: "top" } ]).tap(&:validate).errors[:writeback])
      .to eq([ "label “top” is used by another board" ])
    expect(board_with(rating_field: "rank").tap(&:validate).errors[:writeback])
      .to eq([ "field “rank” is used by another board" ])
  end
end
