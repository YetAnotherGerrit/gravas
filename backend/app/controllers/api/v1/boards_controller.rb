module Api
  module V1
    # The home page list: the boards the current user can see in the projects
    # they take part in, with their own voting progress, unfinished boards
    # first. Other projects are reached through their own address.
    class BoardsController < BaseController
      include ApiJson
      before_action :require_login!

      STATUS_ORDER = %w[in_progress not_started done empty].freeze

      def index
        boards = Board.visible_to(current_user).where(project: Project.involving(current_user))
        boards = boards.includes(:project).to_a.map do |board|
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
