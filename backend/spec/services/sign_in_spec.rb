require "rails_helper"

RSpec.describe SignIn do
  let(:github) { create(:forge_instance) }
  let(:gitlab) { create(:forge_instance, :gitlab) }
  let(:token) { Forge::Token.new(access_token: "a", refresh_token: "r", expires_at: 8.hours.from_now, refresh_token_expires_at: nil) }

  def profile(uid: "1", login: "octocat", name: "Octo")
    Forge::Profile.new(uid:, login:, name:, avatar_url: "https://img/#{uid}", account_created_at: 3.years.ago)
  end

  def sign_in(forge: github, profile: self.profile, **opts)
    described_class.new(forge_instance: forge, profile:, token:, **opts).call
  end

  it "creates a user with an identity on first login" do
    user = sign_in
    expect(user).to have_attributes(name: "Octo", avatar_url: "https://img/1")
    expect(user.identities.sole).to have_attributes(login: "octocat", access_token: "a", refresh_token: "r")
    expect(AuditEvent.pluck(:action)).to include("user.created", "user.login")
  end

  it "returns the same user on the next login and updates the identity" do
    first = sign_in
    second = sign_in(profile: profile(login: "renamed"))
    expect(second).to eq(first)
    expect(first.identities.sole.login).to eq("renamed")
  end

  it "stores tokens encrypted" do
    sign_in
    raw = Identity.connection.select_value("SELECT access_token FROM identities")
    expect(raw).to include("\"p\":") # Active Record encryption payload
    expect(JSON.parse(raw)["p"]).not_to eq("a")
  end

  it "links a second forge account to the current user" do
    user = sign_in
    linked = sign_in(forge: gitlab, profile: profile(uid: "9", login: "alice"), current_user: user, link: true)
    expect(linked).to eq(user)
    expect(user.identities.count).to eq(2)
    expect(AuditEvent.last.action).to eq("identity.linked")
  end

  it "refuses to link an account that belongs to someone else" do
    other = sign_in(forge: gitlab, profile: profile(uid: "9", login: "alice"))
    me = sign_in
    expect { sign_in(forge: gitlab, profile: profile(uid: "9", login: "alice"), current_user: me, link: true) }
      .to raise_error(SignIn::Error) { |e| expect(e.code).to eq(:identity_taken) }
    expect(other.identities.count).to eq(1)
  end

  it "rejects anonymized users" do
    user = sign_in
    user.update!(anonymized_at: Time.current)
    expect { sign_in }.to raise_error(SignIn::Error) { |e| expect(e.code).to eq(:account_disabled) }
  end

  describe "instance admins" do
    it "promotes the first login of the unlocked setup session" do
      expect(sign_in(setup_authorized: true)).to be_instance_admin
      expect(AuditEvent.where(action: "admin.granted").sole.data).to include("reason" => "setup")
    end

    it "does not promote logins without setup authorization" do
      expect(sign_in).not_to be_instance_admin
    end

    it "does not promote a second user once an admin exists" do
      create(:user, :admin)
      expect(sign_in(setup_authorized: true)).not_to be_instance_admin
    end

    it "promotes users listed in GRAVAS_INSTANCE_ADMINS, case-insensitively" do
      with_env("GRAVAS_INSTANCE_ADMINS" => "gitlab.example.org:bob, github.com:OctoCat") do
        expect(sign_in).to be_instance_admin
        expect(AuditEvent.where(action: "admin.granted").sole.data).to include("reason" => "env")
      end
    end

    it "ignores the setup rule when GRAVAS_INSTANCE_ADMINS is set" do
      with_env("GRAVAS_INSTANCE_ADMINS" => "github.com:someone-else") do
        expect(sign_in(setup_authorized: true)).not_to be_instance_admin
      end
    end
  end
end
