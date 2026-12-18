module Api
  module V1
    module Projects
      # Manual per-board exclusions (e.g. duplicates or meta issues).
      class ExclusionsController < BaseController
        include ApiJson
        include ProjectScoped
        before_action :require_login!
        before_action :set_project
        before_action :require_project_admin!
        before_action { @board = @project.boards.find(params[:board_id]) }

        def create
          issue = @project.issues.find(params.require(:issue_id))
          @board.exclusions.find_or_create_by!(issue:) do |e|
            e.excluded_by = current_user
            e.reason = params[:reason].to_s.first(200).presence
          end
          BoardMaterializer.new(@board).call
          audit!("board.issue_excluded", subject: @board, issue_id: issue.id)
          render json: { board: board_json(@board.reload) }, status: :created
        end

        def destroy
          @board.exclusions.find_by!(issue_id: params[:issue_id]).destroy!
          BoardMaterializer.new(@board).call
          audit!("board.issue_included", subject: @board, issue_id: params[:issue_id].to_i)
          render json: { board: board_json(@board.reload) }
        end
      end
    end
  end
end
