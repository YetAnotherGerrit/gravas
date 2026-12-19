require "rails_helper"

RSpec.describe "Board write-back API" do
  include ActiveJob::TestHelper

  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository, forge_instance: forge, full_path: "acme/app") }
  let(:board) { create(:board, project:) }
  let(:url) { "/api/v1/projects/#{project.slug}/boards/#{board.id}" }

  def json = response.parsed_body

  before { project.repositories << repository }

  def login_admin
    login_github(forge).tap { project.memberships.create!(user: it, role: "admin") }
  end

  it "saves the settings, records them in the history and writes right away" do
    login_admin
    BoardConfigVersion.record!(board, user: nil)
    expect {
      patch url, params: { board: { writeback: { enabled: true, cadence: "weekly",
        labels: [ { top: 10, name: "Top 10" } ], rating_field: "Gravas" } } }, as: :json
    }.to have_enqueued_job(WritebackJob).with(board.id)
    expect(json["board"]["writeback"]).to eq("enabled" => true, "cadence" => "weekly", "rank_field" => nil,
      "rating_field" => "Gravas", "labels" => [ { "top" => 10, "name" => "Top 10" } ])
    expect(board.config_versions.order(:number).last.changed_keys).to eq([ "writeback" ])

    patch url, params: { board: { writeback: { enabled: true } } }, as: :json
    expect(json.dig("error", "fields", "writeback")).to eq([ "Write-back choose at least one label bucket or field" ])
  end

  it "writes on request and lists the available fields" do
    login_admin
    expect { post "#{url}/writeback" }.to have_enqueued_job(WritebackJob).with(board.id)
    expect(response).to have_http_status(:accepted)

    stub_installation_token
    stub_request(:post, "https://api.github.com/graphql").to_return(status: 200, headers: json_headers,
      body: { data: { repository: { issueFields: { nodes: [
        { __typename: "IssueFieldNumber", id: "IFN_1", name: "Gravas" },
        { __typename: "IssueFieldSingleSelect" }
      ] } } } }.to_json)
    get "#{url}/writeback_options"
    expect(json["repositories"]).to eq([ { "full_path" => "acme/app", "forge" => "github.com", "labels" => true,
      "fields" => true, "reason" => nil, "error" => nil } ])
    expect(json["number_fields"]).to eq([ { "name" => "Gravas", "repositories" => [ "acme/app" ] } ])
  end

  it "is for project admins only" do
    login_github(forge)
    post "#{url}/writeback"
    expect(response).to have_http_status(:forbidden)
    get url
    expect(json["board"]).not_to have_key("writeback")
  end
end
