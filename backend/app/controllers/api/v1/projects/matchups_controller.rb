module Api
  module V1
    module Projects
      # The voting loop: GET matchup gives the next pair (or "done"); POST
      # votes / skips records the answer and returns the next pair right away.
      class MatchupsController < BaseController
        include ApiJson
        include ProjectScoped

        ERROR_STATUS = { invalid_choice: :unprocessable_content, invalid_matchup: :unprocessable_content,
                         matchup_used: :conflict, issue_left_board: :conflict }.freeze

        before_action :require_login!
        before_action :set_project
        before_action :set_board

        def show
          render_next
        end

        def vote
          VoteRecorder.new(@board, current_user, params.require(:token)).vote!(params.require(:choice).to_s)
          render_next(status: :created)
        rescue VoteRecorder::Error => e
          render_recorder_error(e)
        end

        def skip
          VoteRecorder.new(@board, current_user, params.require(:token)).skip!
          render_next
        rescue VoteRecorder::Error => e
          render_recorder_error(e)
        end

        private

        def set_board
          @board = @project.boards.find(params[:board_id])
          reason = @board.vote_blocked_reason(current_user)
          return unless reason
          return render_not_found if reason == :not_visible

          render_error(reason, :forbidden)
        end

        def render_next(status: :ok)
          result = Matchmaking::Matchmaker.new(@board, current_user).call
          render json: { matchup: matchup_json(result.pair), progress: result.progress,
                         next_eligible_at: result.next_eligible_at }, status:
        end

        def matchup_json(pair)
          return nil unless pair

          left, right = pair
          issues = Issue.includes(:repository).where(id: pair).index_by(&:id)
          { token: Matchmaking::Token.issue(board: @board, user: current_user, left_id: left, right_id: right),
            left: issue_json(issues.fetch(left), body: true), right: issue_json(issues.fetch(right), body: true) }
        end

        def render_recorder_error(error)
          render_error error.code, ERROR_STATUS.fetch(error.code)
        end
      end
    end
  end
end
