module Ranking
  # Vote weight per voter in a project, resolved when the ranking is computed:
  # 0 for people the project's voter rules exclude; else a weight override if
  # set, else the project's weight for the voter's highest forge role on any
  # of the project's repositories (default 1).
  class Weights
    def initialize(project)
      @project = project
    end

    def for(voter_ids)
      voter_ids = voter_ids.uniq
      overrides = @project.weight_overrides.where(user_id: voter_ids).pluck(:user_id, :weight).to_h
      roles = roles_for(voter_ids)
      eligible = @project.policy.eligible_ids(voter_ids).to_set
      voter_ids.to_h do |id|
        [ id, eligible.include?(id) ? (overrides[id] || role_weight(roles.fetch(id, "none"))).to_f : 0.0 ]
      end
    end

    def roles_for(user_ids)
      RepositoryPermission.where(user_id: user_ids, repository_id: @project.project_repositories.select(:repository_id))
        .pluck(:user_id, :role).group_by(&:first).transform_values { RepositoryPermission.highest(it.map(&:last)) }
    end

    def role_weight(role)
      value = @project.role_weights[role]
      value.nil? ? 1.0 : value.to_f
    end
  end
end
