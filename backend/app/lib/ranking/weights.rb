module Ranking
  # Vote weight per voter in a project, resolved when the ranking is computed:
  # a weight override if set, else the project's weight for the voter's
  # highest forge role on any of the project's repositories (default 1).
  class Weights
    def initialize(project)
      @project = project
    end

    def for(voter_ids)
      voter_ids = voter_ids.uniq
      overrides = @project.weight_overrides.where(user_id: voter_ids).pluck(:user_id, :weight).to_h
      roles = roles_for(voter_ids)
      voter_ids.to_h { [ it, (overrides[it] || role_weight(roles.fetch(it, "none"))).to_f ] }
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
