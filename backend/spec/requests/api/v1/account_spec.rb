require "rails_helper"

RSpec.describe "Account deletion" do
  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository, forge_instance: forge) }
  let!(:issues) { create_list(:issue, 2, repository:) }
  let(:board) { create(:board, project:) }

  def json = response.parsed_body

  before do
    project.repositories << repository
    BoardMaterializer.new(board).call
  end

  def vote!(user, choice = "left")
    a, b = issues
    token = Matchmaking::Token.issue(board:, user:, left_id: a.id, right_id: b.id)
    VoteRecorder.new(board, user, token).vote!(choice)
  end

  it "anonymizes the account, keeps its votes and logs out" do
    user = login_github(forge, id: 101, login: "octocat")
    vote!(user)
    Skip.create!(project:, voter: user, issue_low_id: issues.first.id, issue_high_id: issues.last.id)

    get "/api/v1/account"
    expect(json["deletion"]).to include("blocked" => false, "sole_admin_projects" => [])

    delete "/api/v1/account"
    expect(response).to have_http_status(:no_content)
    user.reload
    expect(user).to have_attributes(name: nil, avatar_url: nil, anonymized_at: be_present, display_name: "Deleted user")
    expect(user.identities).to be_empty
    expect(Vote.active.where(voter: user).count).to eq(1)
    expect(Skip.where(voter: user)).to be_empty
    tombstone = IdentityTombstone.sole
    expect(tombstone.uid_hmac).to eq(OpenSSL::HMAC.hexdigest("SHA256", IdentityTombstone.key, "github.com:101"))
    expect(tombstone.expires_at).to be_nil
    expect(AuditEvent.where(action: "user.deleted")).to exist
    login_event = AuditEvent.find_by!(action: "user.login")
    expect(login_event.ip).to be_nil
    expect(login_event.data).not_to have_key("login")

    get "/api/v1/session"
    expect(json["user"]).to be_nil
  end

  it "lets a returning person's new vote replace the deleted account's vote" do
    old = login_github(forge, id: 101)
    vote!(old, "left")
    delete "/api/v1/account"

    returning = login_github(forge, id: 101)
    expect(returning).not_to eq(old)
    vote!(returning, "right")
    expect(Vote.active.where(project:).pluck(:voter_id)).to eq([ returning.id ])
  end

  it "keeps the hash only as long as configured" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("GRAVAS_TOMBSTONE_RETENTION_DAYS").and_return("30")
    login_github(forge, id: 101)
    delete "/api/v1/account"
    expect(IdentityTombstone.sole.expires_at).to be_within(1.minute).of(30.days.from_now)

    travel 31.days do
      PrivacyRetentionJob.perform_now
      expect(IdentityTombstone.count).to eq(0)
    end
  end

  it "forgets audit IP addresses after the retention period" do
    old = AuditEvent.record!("user.login", ip: "192.0.2.1")
    old.update_columns(created_at: 91.days.ago)
    recent = AuditEvent.record!("user.login", ip: "192.0.2.2")
    PrivacyRetentionJob.perform_now
    expect(old.reload.ip).to be_nil
    expect(recent.reload.ip).to eq("192.0.2.2")
  end

  it "is blocked while the user is the only admin of a project or the last instance admin" do
    user = login_github(forge, id: 101)
    project.memberships.create!(user:, role: "admin")
    get "/api/v1/account"
    expect(json["deletion"]).to include("blocked" => true,
      "sole_admin_projects" => [ { "slug" => project.slug, "name" => project.name } ])
    delete "/api/v1/account"
    expect(json.dig("error", "code")).to eq("account_deletion_blocked")

    project.memberships.create!(user: create(:user), role: "admin")
    user.update!(instance_admin: true)
    get "/api/v1/account"
    expect(json["deletion"]).to include("blocked" => true, "last_instance_admin" => true, "sole_admin_projects" => [])

    create(:user, instance_admin: true)
    delete "/api/v1/account"
    expect(response).to have_http_status(:no_content)
    expect(ProjectMembership.where(user:)).to be_empty
  end
end
