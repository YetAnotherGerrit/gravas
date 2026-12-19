module Api
  module V1
    # The home page list: every board the current user can see, with their
    # own voting progress. Unfinished boards first.
    class BoardsController < BaseController
      include ApiJson

      STATUS_ORDER = %w[in_progress not_started done empty].freeze

      before_action :require_login!

      def index
        boards = Board.visible_to(current_user).includes(:project).to_a.map do |board|
          result = Matchmaking::Matchmaker.new(board, current_user).call
          board_json(board).merge(project: { slug: board.project.slug, name: board.project.name },
            progress: result.progress, status: status(result))
        end
        boards.sort_by! { [ STATUS_ORDER.index(it[:status]), it[:project][:name].downcase, it[:name].downcase ] }
        render json: { boards: }
      end

      private

      def status(result)
        return "empty" if result.progress[:issues] < 2
        return "done" if result.done?

        result.progress[:votes].zero? ? "not_started" : "in_progress"
      end
    end
  end
end
