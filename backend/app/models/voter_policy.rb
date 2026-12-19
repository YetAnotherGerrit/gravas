# Who may vote in a project. Project admins always may. Applied at vote time
# and, like weights, whenever a ranking is computed: votes of people who no
# longer qualify are kept but not counted.
class VoterPolicy
  MODES = %w[logged_in members invited].freeze
  MEMBER_ROLES = %w[triage write maintain admin].freeze # GitHub triage+ / GitLab Reporter+

  attr_reader :mode, :min_account_age_days

  def initialize(project)
    @project = project
    policy = project.voter_policy.to_h
    @mode = MODES.include?(policy["mode"]) ? policy["mode"] : "logged_in"
    @min_account_age_days = policy["min_account_age_days"].presence&.to_i
  end

  def self.normalize(value)
    value = value.to_h.stringify_keys
    age = value["min_account_age_days"].presence
    { "mode" => value["mode"].to_s, "min_account_age_days" => age && Integer(age, exception: false) || age }.compact
  end

  def self.errors(value)
    errors = []
    errors << "mode must be one of #{MODES.join(', ')}" unless MODES.include?(value["mode"])
    age = value["min_account_age_days"]
    errors << "minimum account age must be between 1 and 3650 days" if age && !(age.is_a?(Integer) && age.between?(1, 3650))
    errors
  end

  def open? = mode == "logged_in" && min_account_age_days.nil?

  # nil when the user may vote, else the reason: :not_member, :not_invited
  # or :account_too_new.
  def blocked_reason(user)
    return :login_required unless user
    return nil if open? || @project.admin?(user)

    reasons_for([ user.id ])[user.id]
  end

  # ids of users who may vote, out of the given ones.
  def eligible_ids(user_ids)
    user_ids = user_ids.uniq
    return user_ids if open?

    blocked = reasons_for(user_ids)
    user_ids.reject { blocked.key?(it) } | (user_ids & admin_ids)
  end

  private

  def admin_ids
    @admin_ids ||= User.instance_admins.pluck(:id) | @project.memberships.admins.pluck(:user_id)
  end

  # { user_id => reason } for users who may not vote (ignoring admin rights).
  def reasons_for(user_ids)
    identities = Identity.where(user_id: user_ids).pluck(:user_id, :forge_instance_id, :login, :account_created_at)
    by_user = identities.group_by(&:first)
    roles = mode == "members" ? Ranking::Weights.new(@project).roles_for(user_ids) : {}
    invites = mode == "invited" ? @project.invites.pluck(:forge_instance_id, :login).to_set : Set.new
    cutoff = min_account_age_days&.days&.ago

    user_ids.each_with_object({}) do |id, blocked|
      list = by_user.fetch(id, [])
      reason = if mode == "members" && !MEMBER_ROLES.include?(roles[id])
        :not_member
      elsif mode == "invited" && list.none? { |_, forge, login, _| invites.include?([ forge, login.downcase ]) }
        :not_invited
      elsif cutoff && list.none? { |*, created| created && created <= cutoff }
        :account_too_new
      end
      blocked[id] = reason if reason
    end
  end
end
