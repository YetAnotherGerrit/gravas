module Api
  module V1
    # The home page list: every board the current user can see, with their
    # own voting progress, unfinished boards first. Without login: the boards
    # whose ranking is public.
    class BoardsController < BaseController
      include ApiJson

      STATUS_ORDER = %w[in_progress not_started done empty].freeze

      def index
        return render json: { boards: public_boards } unless current_user

        boards = Board.visible_to(current_user).includes(:project).to_a.map do |board|
          result = Matchmaking::Matchmaker.new(board, current_user).call
          board_json(board).merge(project: { slug: board.project.slug, name: board.project.name },
            progress: result.progress, status: status(result))
        end
        boards.sort_by! { [ STATUS_ORDER.index(it[:status]), it[:project][:name].downcase, it[:name].downcase ] }
        render json: { boards: }
      end

      private

      def public_boards
        Board.ranking_public.includes(:project).to_a
          .sort_by { [ it.project.name.downcase, it.name.downcase ] }
          .map { board_json(it).merge(project: { slug: it.project.slug, name: it.project.name }) }
      end

      def status(result)
        return "empty" if result.progress[:issues] < 2
        return "done" if result.done?

        result.progress[:votes].zero? ? "not_started" : "in_progress"
      end
    end
  end
end
