require "rails_helper"

RSpec.describe VoterPolicy do
  let!(:forge) { github_forge }
  let(:project) { create(:project) }
  let(:repository) { create(:repository) }
  let(:user) { create(:user) }
  let!(:identity) { create(:identity, user:, forge_instance: forge, login: "Ada", account_created_at: 2.years.ago) }

  before { project.repositories << repository }

  def policy(**rule)
    project.update!(voter_policy: { "mode" => "logged_in" }.merge(rule.stringify_keys))
    project.reload.policy
  end

  it "lets every logged-in user vote by default" do
    expect(policy.blocked_reason(user)).to be_nil
    expect(policy.blocked_reason(nil)).to eq(:login_required)
  end

  it "requires Triage/Reporter or higher for members" do
    rule = policy(mode: "members")
    expect(rule.blocked_reason(user)).to eq(:not_member)
    RepositoryPermission.create!(repository:, user:, role: "read", synced_at: Time.current)
    expect(rule.blocked_reason(user)).to eq(:not_member)
    RepositoryPermission.sole.update!(role: "triage")
    expect(rule.blocked_reason(user)).to be_nil
  end

  it "matches invites by forge and login, case-insensitively" do
    rule = policy(mode: "invited")
    expect(rule.blocked_reason(user)).to eq(:not_invited)
    project.invites.create!(forge_instance: forge, login: "ADA", created_at: Time.current)
    expect(rule.blocked_reason(user)).to be_nil
  end

  it "checks the forge account age; unknown age does not qualify" do
    expect(policy(min_account_age_days: 365).blocked_reason(user)).to be_nil
    expect(policy(min_account_age_days: 1000).blocked_reason(user)).to eq(:account_too_new)
    identity.update!(account_created_at: nil)
    expect(policy(min_account_age_days: 1).blocked_reason(user)).to eq(:account_too_new)
  end

  it "never blocks project admins" do
    project.memberships.create!(user:, role: "admin")
    rule = policy(mode: "invited", min_account_age_days: 3000)
    expect(rule.blocked_reason(user)).to be_nil
    expect(rule.eligible_ids([ user.id, create(:user).id ])).to eq([ user.id ])
  end

  it "validates the rule" do
    project.voter_policy = { "mode" => "everyone" }
    expect(project).not_to be_valid
    project.voter_policy = { "mode" => "members", "min_account_age_days" => "0" }
    expect(project).not_to be_valid
    project.voter_policy = { "mode" => "members", "min_account_age_days" => "" }
    expect(project).to be_valid
    expect(project.voter_policy).to eq("mode" => "members")
  end

  it "stops counting votes of people who no longer qualify, and counts them again when relaxed" do
    board = create(:board, project:)
    a, b = create_list(:issue, 2, repository:)
    BoardMaterializer.new(board).call
    Vote.create!(project:, issue_low_id: a.id, issue_high_id: b.id, outcome: "low", voter: user,
      matchup_nonce: "x", created_at: Time.current)
    expect(Ranking::Replay.new(board.reload).call.votes_count).to eq(1)
    policy(mode: "invited")
    expect(Ranking::Replay.new(board.reload).call.votes_count).to eq(0)
    policy(mode: "logged_in")
    expect(Ranking::Replay.new(board.reload).call.votes_count).to eq(1)
  end
end
