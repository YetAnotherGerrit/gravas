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
        before_action :set_board, only: %i[show update destroy issues versions revert ranking_preview
          writeback writeback_options]

        def index
          boards = @project.boards.visible_to(current_user).order(:name)
          render json: { boards: boards.map { board_json(it) } }
        end

        def show
          render json: { board: board_json(@board) }
        end

        def create
          board = @project.boards.new
          if BoardSettings.new(board, user: current_user).save(board_params)
            audit!("board.created", subject: board, project: @project.slug)
            render json: { board: board_json(board.reload) }, status: :created
          else
            render_validation_errors(board)
          end
        end

        def update
          if BoardSettings.new(@board, user: current_user).save(board_params)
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

        # GET versions: the board's settings history, newest first.
        def versions
          versions = @board.config_versions.includes(:created_by).order(number: :desc).limit(100)
          render json: { versions: versions.map { version_json(it) } }
        end

        # POST versions/:number/revert: saves an old version's settings as a
        # new version.
        def revert
          version = @board.config_versions.find_by!(number: params[:number])
          if BoardSettings.new(@board, user: current_user).revert(version)
            audit!("board.reverted", subject: @board, to_version: version.number)
            render json: { board: board_json(@board.reload) }
          else
            render_validation_errors(@board)
          end
        end

        # POST ranking_preview { board: { filter, algorithm, algo_params, decay_half_life_days } }:
        # how the ranking would change with these settings, without saving.
        def ranking_preview
          proposed = @board.dup
          proposed.id = @board.id
          proposed.assign_attributes(board_params.slice(*Board::RANKING_FIELDS, "filter"))
          return render_validation_errors(proposed) unless proposed.valid?

          render json: RankingPreview.new(@board, proposed).call.then { preview_json(it) }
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

        public

        # "Write now": runs the board's write-back without waiting for its interval.
        def writeback
          WritebackJob.perform_later(@board.id)
          audit!("board.writeback_started", subject: @board)
          head :accepted
        end

        # What write-back can do in the project's repositories, and the number
        # fields available for rank and rating.
        def writeback_options
          fields = Hash.new { |hash, key| hash[key] = [] }
          repositories = @project.repositories.includes(:forge_instance).order(:full_path).map do |repository|
            adapter = repository.forge_instance.adapter
            support = adapter.writeback_support(repository)
            error = nil
            if support[:fields]
              begin
                adapter.number_fields(repository).each_key { fields[it] << repository.full_path }
              rescue Forge::Error => e
                error = e.message
              end
            end
            { full_path: repository.full_path, forge: repository.forge_instance.host, labels: support[:labels],
              fields: support[:fields], reason: support[:reason], error: }
          end
          render json: { repositories:, number_fields: fields.sort.map { |name, paths| { name:, repositories: paths } } }
        end

        private

        def version_json(version)
          { number: version.number, config: version.config, changed_keys: version.changed_keys,
            reverted_from: version.reverted_from, created_at: version.created_at,
            created_by: version.created_by&.display_name }
        end

        def preview_json(preview)
          issues = Issue.includes(:repository).where(id: preview[:changes].map { it[:issue_id] }).index_by(&:id)
          preview.merge(changes: preview[:changes].map { it.merge(issue: issue_json(issues.fetch(it[:issue_id]))) })
        end

        def board_params
          permitted = params.require(:board).permit(:name, :coverage_k, :visibility, :decay_half_life_days, :algorithm)
          if params[:board].key?(:algo_params)
            permitted[:algo_params] = params[:board].fetch(:algo_params, {})
              .permit(*Ranking::ALGORITHMS.values.flat_map(&:keys).uniq).to_h
          end
          permitted[:filter] = BoardFilter.normalize(params[:board][:filter]) if params[:board].key?(:filter)
          if params[:board].key?(:writeback)
            permitted[:writeback] = params[:board].fetch(:writeback, {})
              .permit(:enabled, :cadence, :rank_field, :rating_field, labels: %i[top name]).to_h
          end
          permitted
        end
      end
    end
  end
end
