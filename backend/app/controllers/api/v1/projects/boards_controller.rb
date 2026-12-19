module Api
  module V1
    module Projects
      class BoardsController < BaseController
        include ApiJson
        include ProjectScoped
        PER_PAGE = 50

        before_action :require_login!
        before_action :set_project
        before_action :require_project_admin!, except: %i[index show issues]
        before_action :set_board, only: %i[show update destroy issues]

        def index
          boards = @project.boards.visible_to(current_user).order(:name)
          render json: { boards: boards.map { board_json(it) } }
        end

        def show
          render json: { board: board_json(@board) }
        end

        def create
          board = @project.boards.new(board_params)
          if board.save
            BoardMaterializer.new(board).call
            audit!("board.created", subject: board, project: @project.slug)
            render json: { board: board_json(board.reload) }, status: :created
          else
            render_validation_errors(board)
          end
        end

        def update
          if @board.update(board_params)
            BoardMaterializer.new(@board).call if @board.saved_change_to_filter?
            Board.request_recompute(@board.id, wait: 0) if @board.saved_changes.keys.intersect?(Board::RANKING_FIELDS)
            audit!("board.updated", subject: @board, changed: @board.saved_changes.keys - %w[updated_at])
            render json: { board: board_json(@board.reload) }
          else
            render_validation_errors(@board)
          end
        end

        def destroy
          @board.destroy!
          audit!("board.deleted", project: @project.slug, name: @board.name)
          head :no_content
        end

        # The board's issues; excluded=1 lists the manually excluded ones.
        def issues
          scope = if params[:excluded].present?
            Issue.where(id: @board.exclusions.select(:issue_id))
          else
            @board.issues
          end
          scope = scope.where("issues.title ILIKE ?", "%#{Issue.sanitize_sql_like(params[:q])}%") if params[:q].present?
          page = [ params[:page].to_i, 1 ].max
          total = scope.count
          issues = scope.includes(:repository).order(forge_updated_at: :desc, id: :desc)
            .offset((page - 1) * PER_PAGE).limit(PER_PAGE)
          render json: { issues: issues.map { issue_json(it) }, page:, per_page: PER_PAGE, total: }
        end

        # Live count + sample for the filter builder, without saving.
        def preview
          filter = BoardFilter.new(params.fetch(:filter, {}), project: @project)
          return render_error(:validation_failed, :unprocessable_content, detail: filter.errors.to_sentence) if filter.errors.any?

          scope = filter.scope
          render json: {
            count: scope.count,
            sample: scope.includes(:repository).order(forge_updated_at: :desc).limit(10).map { issue_json(it) }
          }
        end

        private

        def set_board
          @board = @project.boards.find(params[:id])
          render_not_found unless @board.visible_to?(current_user)
        end

        def board_params
          permitted = params.require(:board).permit(:name, :prompt, :criterion_key, :coverage_k, :visibility,
            :revote_after_days, :decay_half_life_days, :algorithm)
          if params[:board].key?(:algo_params)
            permitted[:algo_params] = params[:board].fetch(:algo_params, {})
              .permit(*Ranking::ALGORITHMS.values.flat_map(&:keys).uniq).to_h
          end
          permitted[:filter] = BoardFilter.normalize(params[:board][:filter]) if params[:board].key?(:filter)
          permitted
        end
      end
    end
  end
end
