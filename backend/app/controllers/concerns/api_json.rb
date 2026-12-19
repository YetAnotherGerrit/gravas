# JSON shapes shared by API controllers. Secrets are never serialized; the admin
# view only learns whether they are set.
module ApiJson
  private

  def user_json(user, identities: true)
    json = { id: user.id, name: user.display_name, avatar_url: user.avatar_url,
             instance_admin: user.instance_admin, last_login_at: user.last_login_at, created_at: user.created_at }
    json[:identities] = user.identities.includes(:forge_instance).order(:id).map { identity_json(it) } if identities
    json
  end

  def identity_json(identity)
    { id: identity.id, forge_instance_id: identity.forge_instance_id, forge: identity.forge_instance.host,
      kind: identity.forge_instance.kind, login: identity.login, name: identity.name,
      avatar_url: identity.avatar_url, account_created_at: identity.account_created_at }
  end

  def forge_json(forge)
    { id: forge.id, kind: forge.kind, name: forge.name, base_url: forge.base_url, host: forge.host }
  end

  def forge_admin_json(forge)
    forge_json(forge).merge(
      enabled: forge.enabled, api_url: forge.api_url, client_id: forge.client_id, scopes: forge.scopes,
      app_id: forge.app_id, app_slug: forge.app_slug,
      client_secret_set: forge.client_secret.present?, private_key_set: forge.private_key.present?,
      webhook_secret_set: forge.webhook_secret.present?,
      identities_count: forge.identities.size, created_at: forge.created_at
    )
  end

  def project_json(project, detail: false)
    admin = project.admin?(current_user)
    json = { slug: project.slug, name: project.name, description: project.description,
             can_admin: admin, revote_after_days: project.revote_after_days,
             voter_policy: project.policy.then { { mode: it.mode, min_account_age_days: it.min_account_age_days } },
             created_at: project.created_at }
    json.merge!(project_counts(project, admin))
    json[:boards] = landing_boards(project).order(:name).map { board_json(it) } if detail
    json
  end

  # Admins count everything; everyone else only public repositories and the
  # boards they can open.
  def project_counts(project, admin)
    return { repositories_count: project.project_repositories.size, boards_count: project.boards.size } if admin

    { repositories_count: project.repositories.where(private: false).count,
      boards_count: landing_boards(project).count }
  end

  # Boards listed on a project's page: those the user can see, or without
  # login those with a public ranking.
  def landing_boards(project)
    return project.boards.ranking_public unless current_user
    return project.boards if project.admin?(current_user)

    project.boards.visible_to(current_user)
  end

  def repository_json(repository, project: nil)
    json = { id: repository.id, forge_instance_id: repository.forge_instance_id, forge: repository.forge_instance.host,
             kind: repository.forge_instance.kind, full_path: repository.full_path, html_url: repository.html_url,
             private: repository.private, sync_status: repository.sync_status, sync_error: repository.sync_error,
             last_synced_at: repository.last_synced_at, open_issues_count: repository.issues.open.count }
    if repository.forge_instance.gitlab? && project&.admin?(current_user)
      json[:webhook] = { configured: repository.webhook_id.present?, url: repository.webhook_url(request.base_url),
                         secret: repository.webhook_secret }
    end
    json
  end

  def board_json(board)
    { id: board.id, name: board.name, filter: board.filter,
      algorithm: board.algorithm, coverage_k: board.coverage_k, visibility: board.visibility,
      issues_count: board.issues_count, materialized_at: board.materialized_at, exclusions_count: board.exclusions.size,
      updated_at: board.updated_at,
      decay_half_life_days: board.decay_half_life_days,
      algo_params: Ranking.params_for(board.algorithm, board.algo_params),
      ranking_public: board.ranking_public?,
      can_vote: board.votable_by?(current_user), vote_blocked_reason: board.vote_blocked_reason(current_user),
      can_view_ranking: board.ranking_visible_to?(current_user) }
      .merge(board.project.admin?(current_user) ? writeback_json(board) : {})
  end

  # Write-back settings and the last run, for project admins.
  def writeback_json(board)
    { writeback: board.writeback_config.then { { enabled: it.enabled?, cadence: it.cadence, labels: it.labels,
                                                rank_field: it.rank_field, rating_field: it.rating_field } },
      writeback_ran_at: board.writeback_ran_at, writeback_error: board.writeback_error }
  end

  def issue_json(issue, body: false)
    json = { id: issue.id, number: issue.number, title: issue.title, state: issue.state, html_url: issue.html_url,
             repository: issue.repository.full_path, labels: issue.labels.map { { name: it, color: issue.label_colors[it] } },
             issue_type: issue.issue_type, issue_type_color: issue.issue_type_color, milestone: issue.milestone, assignees: issue.assignees,
             author: issue.author, reactions: issue.reactions, forge_updated_at: issue.forge_updated_at }
    json[:body_html] = issue.body_html if body
    json
  end

  def oauth_callback_url
    "#{request.base_url}/auth/callback"
  end
end
