module Api
  module V1
    module Projects
      # Vote weights and voter audit of a project: a weight per forge role,
      # per-user overrides, voting activity (with a flag for unusual speed),
      # and voiding or restoring a person's votes. Applied retroactively:
      # every change recomputes the project's rankings.
      class WeightsController < BaseController
        include ProjectScoped

        before_action :require_login!
        before_action :set_project
        before_action :require_project_admin!

        def show
          render json: weights_json
        end

        # PATCH { role_weights: { admin: 3, write: 2, ... } }
        def update
          weights = params.require(:role_weights).permit(*RepositoryPermission::ROLES).to_h
          parsed = weights.transform_values { Float(it, exception: false) }
          invalid = parsed.select { |_, v| v.nil? || !v.between?(0, 100) }.keys
          return render_error(:validation_failed, :unprocessable_content, detail: "invalid weight for #{invalid.join(', ')}") if invalid.any?

          @project.update!(role_weights: @project.role_weights.merge(parsed))
          audit!("project.role_weights", subject: @project, role_weights: @project.role_weights)
          recompute
          render json: weights_json
        end

        # PUT voters/:user_id { weight: 2.5 } or { weight: null } to remove.
        def override
          user = User.find(params[:user_id])
          if params[:weight].blank?
            @project.weight_overrides.where(user:).delete_all
          else
            weight = Float(params[:weight], exception: false)
            return render_error(:validation_failed, :unprocessable_content, detail: "weight must be between 0 and 100") unless weight&.between?(0, 100)

            @project.weight_overrides.find_or_initialize_by(user:).update!(weight:, set_by: current_user)
          end
          audit!("project.weight_override", subject: @project, user_id: user.id, weight: params[:weight].presence)
          recompute
          render json: weights_json
        end

        # POST voters/:user_id/void { reason }: the person's active votes stop
        # counting (kept for the audit; see restore).
        def void
          user = User.find(params[:user_id])
          reason = params[:reason].to_s.strip.first(200).presence || "voided by project admin"
          count = @project.votes.active.where(voter: user).update_all(voided_at: Time.current, void_reason: reason)
          audit!("project.votes_voided", subject: @project, user_id: user.id, count:, reason:)
          recompute
          render json: weights_json
        end

        # POST voters/:user_id/restore: voided votes count again, except on
        # pairs the person has voted on since.
        def restore
          user = User.find(params[:user_id])
          count = 0
          Vote.transaction do
            @project.votes.where(voter: user, superseded_at: nil).where.not(voided_at: nil).order(created_at: :desc).each do |vote|
              taken = @project.votes.active.exists?(voter: user, issue_low_id: vote.issue_low_id, issue_high_id: vote.issue_high_id)
              next if taken

              vote.update_columns(voided_at: nil, void_reason: nil)
              count += 1
            end
          end
          audit!("project.votes_restored", subject: @project, user_id: user.id, count:)
          recompute
          render json: weights_json
        end

        private

        def recompute
          Board.request_recompute(@project.boards.pluck(:id), wait: 0)
        end

        def weights_json
          voter_ids = @project.votes.distinct.pluck(:voter_id)
          ids = voter_ids | @project.weight_overrides.pluck(:user_id)
          resolver = Ranking::Weights.new(@project)
          roles = resolver.roles_for(ids)
          effective = resolver.for(ids)
          overrides = @project.weight_overrides.where(user_id: ids).pluck(:user_id, :weight).to_h
          votes = @project.votes.active.where(voter_id: ids).group(:voter_id).count
          activity = Activity.new(@project, ids)
          policy = @project.policy
          eligible = policy.eligible_ids(ids).to_set
          users = User.where(id: ids).includes(identities: :forge_instance).sort_by { [ -votes.fetch(it.id, 0), it.display_name.downcase ] }
          {
            role_weights: RepositoryPermission::ROLES.to_h { [ it, resolver.role_weight(it) ] },
            voters: users.map do |user|
              { id: user.id, name: user.display_name, avatar_url: user.avatar_url,
                logins: user.identities.map { "#{it.forge_instance.host}:#{it.login}" },
                role: roles.fetch(user.id, "none"), votes: votes.fetch(user.id, 0),
                override: overrides[user.id]&.to_f, weight: effective.fetch(user.id),
                eligible: eligible.include?(user.id),
                blocked_reason: (policy.blocked_reason(user) unless eligible.include?(user.id)),
                **activity.for(user.id) }
            end
          }
        end
      end
    end
  end
end
