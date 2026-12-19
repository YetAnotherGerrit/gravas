module Api
  module V1
    module Projects
      # Values for the board filter builder: labels, milestones, issue types and
      # assignees that occur in the project's issues, with counts.
      class FacetsController < BaseController
        include ProjectScoped
        before_action :require_login!
        before_action :set_project
        before_action :require_project_admin!

        def show
          issues = @project.issues.where.not(state: "deleted")
          render json: {
            labels: labels(issues),
            milestones: count(issues.where.not(milestone: nil).group(:milestone)),
            issue_types: issue_types(issues),
            assignees: count(issues.group(Arel.sql("jsonb_array_elements_text(issues.assignees)"))),
            repositories: @project.repositories.order(:full_path).map { { id: it.id, full_path: it.full_path } }
          }
        end

        private

        def labels(issues)
          counts = issues.group(Arel.sql("jsonb_array_elements_text(issues.labels)")).count
          colors = issues.where("jsonb_array_length(issues.labels) > 0").pluck(:label_colors).reduce({}, :merge)
          counts.sort_by { |name, n| [ -n, name.downcase ] }.map { |name, n| { name:, color: colors[name], count: n } }
        end

        def issue_types(issues)
          colors = issues.where.not(issue_type_color: nil).distinct.pluck(:issue_type, :issue_type_color).to_h
          count(issues.where.not(issue_type: nil).group(:issue_type)).map { it.merge(color: colors[it[:name]]) }
        end

        def count(relation)
          relation.count.sort_by { |name, n| [ -n, name.to_s.downcase ] }.map { |name, n| { name:, count: n } }
        end
      end
    end
  end
end
