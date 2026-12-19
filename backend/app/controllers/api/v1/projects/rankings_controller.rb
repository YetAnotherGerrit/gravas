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

        # Ranked issues first, then the board's issues the last computation
        # did not include yet (added since), so the page lists the whole board.
        def show
          snapshot = @board.live_snapshot
          ranked = snapshot ? snapshot.ratings.where(issue_id: @board.board_issues.select(:issue_id)) : Rating.none
          unranked = @board.issues
          unranked = unranked.where.not(id: snapshot.ratings.select(:issue_id)) if snapshot
          if params[:q].present?
            pattern = "%#{Issue.sanitize_sql_like(params[:q])}%"
            ranked = ranked.joins(:issue).where("issues.title ILIKE ?", pattern)
            unranked = unranked.where("issues.title ILIKE ?", pattern)
          end
          page = [ params[:page].to_i, 1 ].max
          offset = (page - 1) * PER_PAGE
          ranked_total = ranked.count
          entries = ranked.includes(issue: :repository).order(:rank).offset(offset).limit(PER_PAGE)
            .map { rating_json(it) }
          if entries.size < PER_PAGE
            entries += unranked.includes(:repository).order(:id)
              .offset([ offset - ranked_total, 0 ].max).limit(PER_PAGE - entries.size)
              .map { unranked_json(it) }
          end

          expires_in 1.minute, public: true if @board.ranking_public? && current_user.nil?
          render json: {
            project: { slug: @project.slug, name: @project.name },
            board: board_json(@board),
            snapshot: snapshot && { computed_at: snapshot.computed_at, algorithm: snapshot.algorithm,
                                    votes_count: snapshot.votes_count, confidence: snapshot.confidence.round(3) },
            pending: @board.recompute_requested_at.present?,
            ranking: entries,
            page:, per_page: PER_PAGE, total: ranked_total + unranked.count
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

        def unranked_json(issue)
          { rank: nil, score: nil, uncertainty: nil, matches: 0, issue: issue_json(issue) }
        end
      end
    end
  end
end
