module Api
  module V1
    module Projects
      # A board's live ranking. Public boards are readable without login
      # (and cacheable); see Board#ranking_visible_to?.
      class RankingsController < BaseController
        include ApiJson
        include ProjectScoped
        PER_PAGE = 50

        before_action :set_project
        before_action :set_board

        def show
          snapshot = @board.live_snapshot
          scope = snapshot ? snapshot.ratings.where(issue_id: @board.board_issues.select(:issue_id)) : Rating.none
          scope = scope.joins(:issue).where("issues.title ILIKE ?", "%#{Issue.sanitize_sql_like(params[:q])}%") if params[:q].present?
          page = [ params[:page].to_i, 1 ].max
          total = scope.count
          ratings = scope.includes(issue: :repository).order(:rank).offset((page - 1) * PER_PAGE).limit(PER_PAGE)

          expires_in 1.minute, public: true if @board.ranking_public? && current_user.nil?
          render json: {
            project: { slug: @project.slug, name: @project.name },
            board: board_json(@board),
            snapshot: snapshot && { computed_at: snapshot.computed_at, algorithm: snapshot.algorithm,
                                    votes_count: snapshot.votes_count, confidence: snapshot.confidence.round(3) },
            pending: @board.recompute_requested_at.present?,
            ranking: ratings.map { rating_json(it) },
            page:, per_page: PER_PAGE, total:
          }
        end

        private

        def set_board
          @board = @project.boards.find(params[:board_id])
          return if @board.ranking_visible_to?(current_user)

          current_user ? render_not_found : render_error(:unauthenticated, :unauthorized)
        end

        def rating_json(rating)
          { rank: rating.rank, score: rating.score.round(1), uncertainty: rating.uncertainty.round(1),
            matches: rating.matches, issue: issue_json(rating.issue) }
        end
      end
    end
  end
end
