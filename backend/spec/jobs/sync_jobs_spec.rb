require "rails_helper"

RSpec.describe IssueSyncJob do
  include ActiveJob::TestHelper

  let(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository, forge_instance: forge, forge_repo_id: "555", installation_id: 77) }
  let!(:board) { create(:board, project:) }

  before do
    project.project_repositories.create!(repository:)
    stub_installation_token
  end

  def stub_issues(issues, query: {}, headers: {})
    stub_request(:get, %r{api.github.com/repositories/555/issues}).with(query: hash_including(query))
      .to_return(status: 200, headers: json_headers(headers), body: issues.to_json)
  end

  it "syncs issues, records the cursor and materializes boards" do
    stub_issues([ gh_issue(id: 1, updated_at: "2026-03-01T10:00:00Z"), gh_issue(id: 2, updated_at: "2026-03-02T10:00:00Z") ],
      headers: { "ETag" => '"abc"' })

    perform_enqueued_jobs { described_class.perform_now(repository.id) }

    expect(repository.reload).to have_attributes(sync_status: "ok", sync_etag: '"abc"',
      synced_until: Time.utc(2026, 3, 2, 10))
    expect(board.reload.issues_count).to eq(2)
  end

  it "asks only for changes since the cursor (with overlap)" do
    repository.update!(synced_until: Time.utc(2026, 3, 2, 10))
    stub = stub_issues([], query: { "since" => "2026-03-02T09:58:00Z" })
    described_class.perform_now(repository.id)
    expect(stub).to have_been_requested
  end

  it "marks missing issues as deleted on a full sync" do
    create(:issue, repository:, forge_issue_id: "1")
    create(:issue, repository:, forge_issue_id: "gone")
    stub_issues([ gh_issue(id: 1) ])
    described_class.perform_now(repository.id, full: true)
    expect(repository.issues.find_by(forge_issue_id: "gone").state).to eq("deleted")
    expect(repository.reload.last_full_sync_at).to be_present
  end

  it "records access errors on the repository" do
    stub_request(:get, %r{api.github.com/repositories/555/issues}).to_return(status: 404, body: "{}")
    described_class.perform_now(repository.id)
    expect(repository.reload).to have_attributes(sync_status: "error", sync_error: /not accessible/)
  end

  it "reschedules itself after a rate limit" do
    reset = 10.minutes.from_now
    stub_request(:get, %r{api.github.com/repositories/555/issues})
      .to_return(status: 429, headers: { "Retry-After" => "600" }, body: "")
    expect { described_class.perform_now(repository.id) }.to have_enqueued_job(described_class)
      .with(repository.id, full: false).at(a_value_within(10.seconds).of(reset + 5.seconds))
  end
end

RSpec.describe PollReposJob do
  include ActiveJob::TestHelper

  it "enqueues syncs for linked repositories that are due, full once a day" do
    project = create(:project)
    due = create(:repository, last_synced_at: 1.hour.ago, last_full_sync_at: 2.hours.ago)
    fresh = create(:repository, forge_instance: due.forge_instance, last_synced_at: 1.minute.ago)
    never_full = create(:repository, forge_instance: due.forge_instance, last_synced_at: nil)
    create(:repository, forge_instance: due.forge_instance, last_synced_at: nil) # not in any project
    [ due, fresh, never_full ].each { project.project_repositories.create!(repository: it) }

    described_class.perform_now

    expect(IssueSyncJob).to have_been_enqueued.with(due.id, full: false)
    expect(IssueSyncJob).to have_been_enqueued.with(never_full.id, full: true)
    expect(enqueued_jobs.size).to eq(2)
  end
end
